#include "World.hpp"
#include <algorithm>
#include <array>
#include <cmath>
#include <cstring>
#include <fstream>
#include <filesystem>
#include <regex>
#include <sstream>
#include <stdexcept>

namespace
{
struct Block
{
    int offset, length, version, compressed;
};

struct Section
{
    const char *data;
    size_t size;

    template<class T>
    T read(size_t index, size_t stride = sizeof(T), size_t field = 0) const
    {
        if (index >= size / stride || field + sizeof(T) > stride)
            throw std::runtime_error("Invalid BSP record");
        T result;
        memcpy(&result, data + index * stride + field, sizeof(T));
        return result;
    }

    Vec point(size_t index, size_t stride = 12) const
    {
        auto p = read<std::array<float, 3>>(index, stride);
        return {p[0], p[1], p[2]};
    }

    std::string string(size_t offset) const
    {
        if (offset >= size) throw std::runtime_error("Invalid string offset");
        auto end = std::find(data + offset, data + size, '\0');
        return {data + offset, end};
    }
};

struct Map
{
    std::vector<char> bytes;
    bool hdr = false, wide = false;

    explicit Map(const char *path)
    {
        std::ifstream file(path, std::ios::binary | std::ios::ate);
        auto length = file.tellg();
        if (length < 1036 || length > 512 * 1024 * 1024)
            throw std::runtime_error("Missing or invalid map");
        bytes.resize(length);
        if (!file.seekg(0).read(bytes.data(), length))
            throw std::runtime_error("Cannot read map");
        Section header{bytes.data(), bytes.size()};
        int version = header.read<int>(1);
        wide = version==25;
        if (header.read<int>(0) != 0x50534256 || (version!=20 && version!=21 && !wide))
            throw std::runtime_error("Expected VBSP 20, 21 or 25");
        if (wide && (*this)[26].size)
            throw std::runtime_error("Unsupported wide displacement records");
        hdr = !(*this)[8].size && (*this)[53].size && (*this)[58].size;
    }

    int edgeVertex(int64_t edge) const
    {
        auto edges = (*this)[12];
        return wide ? edges.read<int>(std::abs(edge),8,edge<0 ? 4 : 0)
                    : edges.read<uint16_t>(std::abs(edge),4,edge<0 ? 2 : 0);
    }

    Section operator[](int index) const
    {
        Section header{bytes.data() + 8, 1024};
        auto block = header.read<Block>(index);
        if (block.compressed || block.offset < 0 || block.length < 0 ||
            size_t(block.offset) + block.length > bytes.size())
            throw std::runtime_error("Invalid or compressed BSP section");
        return {bytes.data() + block.offset, size_t(block.length)};
    }
};

Vec ParseVector(const std::string &text)
{
    float x, y, z;
    if (!(std::istringstream(text) >> x >> y >> z))
        throw std::runtime_error("Invalid entity coordinates [" + text.substr(0,100) + "]");
    return {x, y, z};
}

struct Entity
{
    std::unordered_map<std::string,std::string> fields;
    std::vector<std::string> outputs;

    explicit Entity(const std::string &text)
    {
        static const std::regex pair(R"kv("([^"]+)"\s*"([^"]*)")kv");
        for (std::sregex_iterator it(text.begin(),text.end(),pair), end; it != end; ++it)
        {
            auto key = (*it)[1].str(), value = (*it)[2].str();
            if (key == "OnStartTouch") outputs.push_back(value);
            fields[key] = value;
        }
    }

    std::string get(const std::string &key, std::string fallback = "") const
    {
        auto it = fields.find(key);
        return it == fields.end() ? fallback : it->second;
    }

    int number(const std::string &key, int fallback = 0) const
    {
        return fields.contains(key) ? std::stoi(fields.at(key)) : fallback;
    }
};

Vec Palette(const std::string &name, Vec base)
{
    if (name.find("HAZZARD") != std::string::npos) return {1, .6f, .08f};
    if (name.find("WATER") != std::string::npos || name.find("ICE") != std::string::npos) return {.14f, .62f, .83f};
    if (name.find("MEASUREWALL") != std::string::npos) return {.95f, .43f, .17f};
    if (name.find("LIGHT") != std::string::npos) return {1, .96f, .83f};
    auto c = [](float x){ return std::sqrt(std::clamp(x, .0324f, .81f)); };
    return {c(base.x), c(base.y), c(base.z)};
}

void AddFace(World &world, const Map &map, int face, Vec origin)
{
    auto faces = map[map.hdr ? 58 : 7];
    int first = map.wide ? faces.read<int>(face,72,8) : faces.read<int>(face,56,4);
    int count = map.wide ? faces.read<int>(face,72,12) : faces.read<short>(face,56,8);
    int texture = map.wide ? faces.read<int>(face,72,16) : faces.read<short>(face,56,10);
    int displacement = map.wide ? faces.read<int>(face,72,20) : faces.read<short>(face,56,12);
    auto info = map[6];
    int flags = info.read<int>(texture, 72, 64);
    if (count > 65536) throw std::runtime_error("Invalid face size");
    if (count < 3 || (flags & 0x86)) return;
    int material = info.read<int>(texture, 72, 68);
    int id = map[2].read<int>(material, 32, 12);
    auto name = map[43].string(map[44].read<int>(id));
    std::transform(name.begin(), name.end(), name.begin(), [](unsigned char ch){ return std::toupper(ch); });
    if (name.starts_with("TOOLS/") && name != "TOOLS/TOOLSBLACK") return;
    if (name.find("WATERBENEATH") != std::string::npos) return;
    bool water = name.find("WATER") != std::string::npos;
    bool ladder = name.find("LADDER") != std::string::npos;
    Vec color = Palette(name, map[2].point(material, 32));
    int kind = water ? 1 : ladder ? 2 : world.surface(material);
    simd_float2 scale{1,1};
    if (kind >= 3)
    {
        color = {1,1,1};
        scale = {float(std::max(1,map[2].read<int>(material,32,16))),
                 float(std::max(1,map[2].read<int>(material,32,20)))};
    }
    int offset = faces.read<int>(face,map.wide ? 72 : 56,map.wide ? 32 : 20);
    auto minimum = faces.read<simd_int2>(face,map.wide ? 72 : 56,map.wide ? 40 : 28);
    auto size = faces.read<simd_int2>(face,map.wide ? 72 : 56,map.wide ? 48 : 36);
    if (size.x < 0 || size.y < 0 || size.x > 4096 || size.y > 4096 ||
        offset < 0 || size_t(offset / 4) + (size.x + 1) * (size.y + 1) > world.lighting.size())
    {
        offset = -1;
        size = {0, 0};
    }
    auto vertex = [&](Vec p, Vec projected)
    {
        auto uv = [&](int start) -> simd_float2
        {
            simd_float4 point{projected.x, projected.y, projected.z, 1};
            return {simd_dot(point, info.read<simd_float4>(texture, 72, start)),
                    simd_dot(point, info.read<simd_float4>(texture, 72, start + 16))};
        };
        auto light = uv(32) - simd_make_float2(float(minimum.x), float(minimum.y));
        return Vertex{p + origin, color, light, uv(0)/scale, {offset < 0 ? -1 : offset / 4, size.x + 1, size.y + 1, kind}};
    };
    std::vector<Vec> corners;
    for (int i = 0; i < count; ++i)
    {
        auto edge = int64_t(map[13].read<int>(int64_t(first) + i));
        int index = map.edgeVertex(edge);
        corners.push_back(map[3].point(index));
    }
    auto &mesh = world.vertices;
    if (displacement < 0)
    {
        for (int i = 2; i < count; ++i)
            for (int corner : {0, i - 1, i})
                mesh.push_back(vertex(corners[corner], corners[corner]));
        return;
    }
    size_t initial = mesh.size();
    Vec start = map[26].point(displacement, 176);
    int base = map[26].read<int>(displacement, 176, 12);
    int power = map[26].read<int>(displacement, 176, 20);
    if (count != 4 || power < 2 || power > 4) throw std::runtime_error("Invalid displacement");
    auto closest = std::min_element(corners.begin(), corners.end(), [&](Vec a, Vec b)
    {
        return simd_distance(a, start) < simd_distance(b, start);
    });
    std::rotate(corners.begin(), closest, corners.end());
    int n = 1 << power;
    auto sample = [&](int x, int y)
    {
        float u = float(x) / n, v = float(y) / n;
        Vec p = (corners[0] * (1-u) + corners[3] * u) * (1-v)
              + (corners[1] * (1-u) + corners[2] * u) * v;
        size_t k = size_t(base) + y * (n + 1) + x;
        return vertex(p + map[33].point(k, 20) * map[33].read<float>(k, 20, 12), p);
    };
    for (int y = 0; y < n; ++y)
        for (int x = 0; x < n; ++x)
        {
            auto a = sample(x,y), b = sample(x+1,y), c = sample(x+1,y+1), d = sample(x,y+1);
            if ((x+y)%2) mesh.insert(mesh.end(), {a,b,d,b,c,d});
            else mesh.insert(mesh.end(), {a,b,c,a,c,d});
        }
    if (map[26].read<int>(displacement, 176, 32) & 1)
        for (size_t i = initial; i < mesh.size(); i += 3)
            world.collision.addTriangle(mesh[i].position, mesh[i+1].position, mesh[i+2].position);
}

void AddOverlays(World &world, const Map &map)
{
    if (map.wide) return;
    auto records = map[45];
    for (size_t i = 0; i < records.size/352; ++i)
    {
        int info = records.read<short>(i,352,4);
        int kind = world.surface(map[6].read<int>(info,72,68));
        if (kind < 3) continue;
        auto range = records.read<simd_float4>(i,352,264);
        auto point = [&](int offset) -> Vec
        {
            auto p = records.read<std::array<float,3>>(i,352,offset);
            return {p[0],p[1],p[2]};
        };
        Vec origin = point(328), normal = point(340);
        Vec u{point(280).z,point(292).z,point(304).z};
        Vec v = simd_cross(normal,u) * (point(316).z == 1 ? -1.f : 1.f);
        struct Corner
        {
            Vec position;
            simd_float2 uv;
        };
        std::vector<Corner> quad;
        for (int j = 0; j < 4; ++j)
        {
            Vec corner = point(280+12*j);
            Vec pos = origin + corner.x*u + corner.y*v;
            simd_float2 uv{j < 2 ? range.x : range.y, j == 1 || j == 2 ? range.w : range.z};
            quad.push_back({pos,uv});
        }
        int count = records.read<uint16_t>(i,352,6) & 0x3fff;
        if (count > 64) throw std::runtime_error("Invalid overlay face count");
        auto faces = map[map.hdr ? 58 : 7];
        for (int j = 0; j < count; ++j)
        {
            int face = records.read<int>(i,352,8+j*4);
            int first = faces.read<int>(face,56,4);
            int length = faces.read<short>(face,56,8);
            if (length < 3) continue;
            int plane = faces.read<uint16_t>(face,56);
            Vec axis = map[1].point(plane,20);
            float alignment = simd_dot(axis,normal);
            if (std::abs(alignment) < .01f) continue;
            if (alignment < 0) axis = -axis;
            Vec center{};
            std::vector<Vec> bounds;
            for (int k = 0; k < length; ++k)
            {
                auto edge = int64_t(map[13].read<int>(int64_t(first)+k));
                auto index = map.edgeVertex(edge);
                bounds.push_back(map[3].point(index));
                center += bounds.back();
            }
            center /= float(length);
            auto polygon = quad;
            for (auto &c : polygon)
                c.position += normal * (simd_dot(center-c.position,axis)/std::abs(alignment));
            for (int k = 0; k < length && polygon.size() >= 3; ++k)
            {
                Vec start = bounds[k];
                Vec inward = simd_cross(axis,bounds[(k+1)%length]-start);
                if (simd_dot(inward,center-start) < 0) inward = -inward;
                std::vector<Corner> clipped;
                auto previous = polygon.back();
                for (auto current : polygon)
                {
                    float a = simd_dot(previous.position-start,inward);
                    float b = simd_dot(current.position-start,inward);
                    if ((a < 0) != (b < 0))
                    {
                        float t = a/(a-b);
                        clipped.push_back({previous.position + (current.position-previous.position)*t,
                                           previous.uv + (current.uv-previous.uv)*t});
                    }
                    if (b >= 0) clipped.push_back(current);
                    previous = current;
                }
                polygon.swap(clipped);
            }
            for (int k = 2; k < int(polygon.size()); ++k)
                for (int index : {0,k-1,k})
                {
                    auto c = polygon[index];
                    world.vertices.push_back({c.position + .25f*axis,{1,1,1},{},c.uv,{-1,0,0,kind}});
                }
        }
        ++world.overlays;
    }
}

void AddSolids(Collision &collision, const Map &map, int model, Vec origin)
{
    std::vector<int> stack{map[14].read<int>(model, 48, 36)};
    std::vector<bool> visited(map[5].size / (map.wide ? 48 : 32));
    std::vector<bool> used(map[18].size / 12);
    while (!stack.empty())
    {
        int node = stack.back();
        stack.pop_back();
        if (node >= 0)
        {
            if (visited.at(node)) continue;
            visited[node] = true;
            for (int field : {4,8}) stack.push_back(map[5].read<int>(node,map.wide ? 48 : 32,field));
            continue;
        }
        size_t leaf = -1LL - node;
        int first = map.wide ? map[10].read<int>(leaf,56,44) : map[10].read<uint16_t>(leaf,32,24);
        int count = map.wide ? map[10].read<int>(leaf,56,48) : map[10].read<uint16_t>(leaf,32,26);
        for (int j = 0; j < count; ++j)
        {
            int id = map.wide ? map[17].read<int>(first+j) : map[17].read<uint16_t>(first+j);
            if (used.at(id)) continue;
            used[id] = true;
            int contents = map[18].read<int>(id,12,8);
            bool water = (contents & 0x20) != 0;
            if (!water && !(contents & 0x0201400b)) continue;
            int side = map[18].read<int>(id,12);
            int sides = map[18].read<int>(id,12,4);
            if (side < 0 || sides < 6 || int64_t(side)+sides > int64_t(map[19].size/(map.wide ? 16 : 8)))
                throw std::runtime_error("Invalid brush");
            Solid solid{};
            solid.minimum = Vec{INFINITY,INFINITY,INFINITY} * -1.f;
            solid.maximum = -solid.minimum;
            solid.ladder = (contents & 0x20000000) != 0;
            for (int k = 0; k < sides; ++k)
            {
                int plane = map.wide ? map[19].read<int>(side+k,16) : map[19].read<uint16_t>(side+k,8);
                Vec n = map[1].point(plane,20);
                float distance = map[1].read<float>(plane,20,12) + simd_dot(n, origin);
                solid.planes.push_back({n,distance});
                for (int axis = 0; axis < 3; ++axis)
                {
                    if (n[(axis+1)%3] != 0 || n[(axis+2)%3] != 0) continue;
                    if (n[axis] == 1) solid.maximum[axis] = std::min(solid.maximum[axis],distance);
                    if (n[axis] == -1) solid.minimum[axis] = std::max(solid.minimum[axis],-distance);
                }
            }
            auto &collection = water ? collision.water : collision.solids;
            collection.push_back(std::move(solid));
        }
    }
}

void ReadLogic(Logic &logic, const Map &map, const Entity &e)
{
    auto type = e.get("classname");
    auto name = e.get("targetname");
    if (type == "filter_activator_name") logic.filters[name] = e.get("filtername");
    if (type == "game_text") logic.messages[name] = e.get("message");
    if (type == "point_template") logic.templates[name] = e.get("Template01");
    if (!type.starts_with("trigger_") && type != "info_landmark" &&
        type != "info_target" && type != "info_teleport_destination") return;
    Target anchor{ParseVector(e.get("origin","0 0 0")), ParseVector(e.get("angles","0 0 0")).y};
    if (!name.empty()) logic.targets[name] = anchor;
    if (!type.starts_with("trigger_") || e.number("StartDisabled",e.number("startdisabled"))) return;

    if (!e.get("model").starts_with("*")) return;
    Trigger z;
    z.anchor = anchor;
    z.kind = type.substr(type.starts_with("trigger_momentum_") ? 17 : 8);
    z.model = std::stoi(e.get("model").substr(1));
    AddSolids(z.volume,map,z.model,anchor.origin);
    if (z.volume.solids.empty()) return;
    z.track = e.number("track_number",-1);
    z.flags = e.number("spawnflags");
    z.zone = e.number("zone_number");
    z.target = e.get("target");
    z.landmark = e.get("landmark");
    z.filter = e.get("filtername");
    z.hold = std::stof(e.get("hold","0.5"));
    z.limit = std::stof(e.get("bhopleavespeed","290"));
    z.startOnJump = e.number("StartOnJump");
    z.resetAngles = e.number("resetang",1) && !(z.flags & 32);
    z.stop = e.number("mode") == 1;
    z.slide = {z.kind == "slide", bool(e.number("AllowingJump")), bool(e.number("StuckOnGround")),
               bool(e.number("DisableGravity"))};
    if (z.kind == "setspeed")
    {
        float angle = ParseVector(e.get("Direction",e.get("HorizontalSpeedAngle","0 0 0"))).y * float(M_PI / 180);
        float speed = std::stof(e.get("HorizontalSpeedAmount",e.get("HorizontalSpeed","0")));
        z.speed = Vec{cosf(angle)*speed,sinf(angle)*speed,std::stof(e.get("VerticalSpeedAmount",e.get("VerticalSpeed","0")))};
        z.keepHorizontal = e.number("KeepHorizontalSpeed",e.number("HorizontalSpeedMode")==4);
        z.keepVertical = e.number("KeepVerticalSpeed",e.number("VerticalSpeedMode")==4);
    }
    for (auto line : e.outputs)
    {
        std::replace(line.begin(),line.end(),char(27),',');
        std::istringstream stream(line);
        std::string target, action, arg, delay;
        std::getline(stream,target,',');
        std::getline(stream,action,',');
        std::getline(stream,arg,',');
        std::getline(stream,delay,',');
        if (action == "Display") z.message = target;
        if (action == "AddOutput" && arg.starts_with("targetname ")) z.assign = arg.substr(11);
        if (action == "ForceSpawn") z.spawn = target;
        if (action == "Kill")
        {
            z.remove = target;
            z.delay = std::stof(delay);
        }
    }
    logic.zones.push_back(std::move(z));
}

void AddModel(World &world, const Map &map, int model, Vec origin)
{
    int first = map[14].read<int>(model, 48, 40);
    int count = map[14].read<int>(model, 48, 44);
    if (first < 0 || count < 0 || int64_t(first) + count > int64_t(map[map.hdr ? 58 : 7].size / (map.wide ? 72 : 56)))
        throw std::runtime_error("Invalid model");
    for (int i = 0; i < count; ++i) AddFace(world, map, first + i, origin);
}
}

World LoadWorld(const char *path)
{
    Map map(path);
    World world;
    LoadAssets(world,path);
    auto light = map[map.hdr ? 53 : 8];
    for (size_t i = 0; i < light.size / 4; ++i)
    {
        auto rgb = light.read<std::array<uint8_t, 4>>(i);
        float value = (rgb[0] + rgb[1] + rgb[2]) / 3.f;
        world.lighting.push_back(std::ldexp(value, int8_t(rgb[3])));
    }
    AddModel(world, map, 0, {});
    AddSolids(world.collision, map, 0, {});
    std::string entities = map[0].string(0);
    std::regex block("\\{[^{}]*\\}");
    bool found = false, primary = false;
    for (std::sregex_iterator it(entities.begin(), entities.end(), block), end; it != end; ++it)
    {
        Entity entity(it->str());
        ReadLogic(world.logic,map,entity);
        auto type = entity.get("classname");
        bool team = type=="info_player_counterterrorist" || type=="info_player_terrorist";
        if (type == "info_player_start" || type == "info_teleport_destination" || team)
        {
            Destination point;
            point.position = ParseVector(entity.get("origin","0 0 0")) + Vec{0,0,64};
            point.yaw = ParseVector(entity.get("angles","0 0 0")).y;
            bool mainStart = entity.number("spawnflags") & 1;
            if ((type=="info_player_start" && (!primary || mainStart)) || (team && !found))
            {
                primary = !team;
                world.spawn = point;
                found = true;
            }
            else if (!team) world.destinations.push_back(point);
        }
        if (type == "func_brush" || type == "func_rotating")
        {
            auto model = entity.get("model");
            if (model.starts_with("*"))
            {
                int index = std::stoi(model.substr(1));
                Vec origin = ParseVector(entity.get("origin","0 0 0"));
                AddModel(world, map, index, origin);
                if (entity.get("Solidity") != "1" && entity.get("StartDisabled") != "1")
                    AddSolids(world.collision, map, index, origin);
            }
        }
    }
    std::ifstream start(std::filesystem::path(path).replace_extension(".start"));
    std::string destination;
    if (std::getline(start,destination) && world.logic.targets.contains(destination))
    {
        const auto &target = world.logic.targets.at(destination);
        world.spawn = {target.origin + Vec{0,0,64},target.yaw};
        found = true;
    }
    if (!found || world.vertices.empty() || world.lighting.empty())
        throw std::runtime_error("Expected a lit map with a player start");
    AddOverlays(world,map);
    std::stable_partition(world.vertices.begin(),world.vertices.end(),[](const Vertex &v)
    {
        return v.tile.w != 1;
    });
    return world;
}
