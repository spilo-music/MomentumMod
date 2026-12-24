#include "World.hpp"
#include <array>
#include <filesystem>
#include <fstream>
#include <stdexcept>

namespace
{
struct Reader
{
    std::ifstream file;

    template<class T>
    T read()
    {
        T value;
        if (!file.read(reinterpret_cast<char *>(&value), sizeof(T)))
            throw std::runtime_error("Incomplete asset pack");
        return value;
    }

    int count(int maximum)
    {
        int n = read<int>();
        if (n < 0 || n > maximum) throw std::runtime_error("Invalid asset count");
        return n;
    }
};

using Pixel = std::array<uint8_t, 4>;

Pixel Color(int value)
{
    return {uint8_t((value >> 11)*255/31), uint8_t(((value >> 5)&63)*255/63),
            uint8_t((value&31)*255/31), 255};
}

Texture Decode(Reader &input)
{
    int w = input.count(8192), h = input.count(8192), format = input.read<int>();
    if (format == 0 && w && h)
    {
        int length = w*h*4;
        if (input.read<int>() != length) throw std::runtime_error("Invalid RGBA texture");
        Texture image{w,h,std::vector<uint8_t>(length)};
        if (!input.file.read(reinterpret_cast<char *>(image.pixels.data()),length))
            throw std::runtime_error("Missing RGBA pixels");
        return image;
    }
    int stride = format == 15 ? 16 : 8;
    int length = ((w+3)/4)*((h+3)/4)*stride;
    if (!w || !h || (format != 13 && format != 15 && format != 20) || input.read<int>() != length)
        throw std::runtime_error("Invalid packed texture");
    std::vector<uint8_t> blocks(length);
    if (!input.file.read(reinterpret_cast<char *>(blocks.data()), length))
        throw std::runtime_error("Missing texture data");
    Texture result{w,h,std::vector<uint8_t>(4*w*h)};
    auto block = blocks.data();
    for (int y = 0; y < h; y += 4)
    for (int x = 0; x < w; x += 4, block += stride)
    {
        auto rgb = block + stride - 8;
        int a = rgb[0] + 256*rgb[1], b = rgb[2] + 256*rgb[3];
        Pixel palette[4]{Color(a),Color(b)};
        for (int i = 0; i < 3; ++i)
        {
            int u = palette[0][i], v = palette[1][i];
            palette[2][i] = a <= b && stride == 8 ? (u+v)/2 : (2*u+v)/3;
            palette[3][i] = a <= b && stride == 8 ? 0 : (u+2*v)/3;
        }
        palette[2][3] = 255;
        palette[3][3] = format == 20 && a <= b ? 0 : 255;
        uint8_t alpha[8]{block[0],block[1]};
        uint64_t bits = 0;
        if (stride == 16)
        {
            int n = alpha[0] > alpha[1] ? 7 : 5;
            alpha[7] = 255;
            for (int i = 1; i < n; ++i)
                alpha[i+1] = ((n-i)*alpha[0]+i*alpha[1])/n;
            for (int i = 7; i >= 2; --i) bits = bits*256 + block[i];
        }
        for (int j = 0; j < 4 && y+j < h; ++j)
        for (int i = 0; i < 4 && x+i < w; ++i)
        {
            auto pixel = palette[(rgb[4+j] >> (2*i)) & 3];
            if (stride == 16) pixel[3] = alpha[(bits >> (3*(4*j+i))) & 7];
            std::copy(pixel.begin(),pixel.end(),result.pixels.begin()+4*((y+j)*w+x+i));
        }
    }
    return result;
}

Placement ReadPlacement(Reader &input)
{
    auto v = input.read<std::array<float,6>>();
    float scale = M_PI/180;
    auto yaw = simd_quaternion(v[4]*scale,Vec{0,0,1});
    auto pitch = simd_quaternion(v[3]*scale,Vec{0,1,0});
    auto roll = simd_quaternion(v[5]*scale,Vec{1,0,0});
    return {{v[0],v[1],v[2]},simd_matrix3x3(simd_mul(simd_mul(yaw,pitch),roll))};
}

void AddHull(Collision &collision, const Placement &pose, const std::vector<Vec> &points)
{
    std::vector<Vec> vertices;
    vertices.reserve(points.size());
    for (Vec p : points) vertices.push_back(pose.origin + simd_mul(pose.rotation,p));
    Solid solid{vertices.front(),vertices.front(),{}};
    for (Vec p : vertices)
    {
        solid.minimum = simd_min(solid.minimum,p);
        solid.maximum = simd_max(solid.maximum,p);
    }
    auto axis = [&](Vec direction)
    {
        if (simd_length_squared(direction) < 1e-8f) return;
        Vec n = simd_normalize(direction);
        for (size_t i = 0; i < solid.planes.size(); i += 2)
            if (simd_length_squared(simd_cross(n,solid.planes[i].normal)) < 1e-10f) return;
        float low = simd_dot(n,vertices.front()), high = low;
        for (Vec p : vertices)
        {
            float d = simd_dot(n,p);
            low = std::min(low,d);
            high = std::max(high,d);
        }
        solid.planes.push_back({n,high});
        solid.planes.push_back({-n,-low});
    };
    for (Vec unit : {Vec{1,0,0},Vec{0,1,0},Vec{0,0,1}}) axis(unit);
    for (size_t i = 0; i < vertices.size(); i += 3)
    {
        Vec a = vertices[i], b = vertices[i+1], c = vertices[i+2];
        axis(simd_cross(b-a,c-a));
        for (Vec edge : {b-a,c-b,a-c})
            for (Vec unit : {Vec{1,0,0},Vec{0,1,0},Vec{0,0,1}}) axis(simd_cross(edge,unit));
    }
    collision.solids.push_back(std::move(solid));
}

void LoadHulls(Collision &collision, const char *path)
{
    Reader input{std::ifstream(std::filesystem::path(path).replace_extension(".hulls"),std::ios::binary)};
    if (!input.file) return;
    if (input.read<uint32_t>() != 0x31484d4d) throw std::runtime_error("Invalid physics pack");
    int groups = input.count(65536);
    size_t triangles = 0;
    for (int i = 0; i < groups; ++i)
    {
        int count = input.count(65536), parts = input.count(4096);
        std::vector<Placement> poses;
        for (int j = 0; j < count; ++j) poses.push_back(ReadPlacement(input));
        for (int j = 0; j < parts; ++j)
        {
            int faces = input.count(2048);
            triangles += size_t(faces)*count;
            if (faces < 4 || triangles > 2000000) throw std::runtime_error("Invalid physics geometry");
            std::vector<Vec> points;
            for (int k = 0; k < faces*3; ++k)
            {
                auto p = input.read<std::array<float,3>>();
                points.push_back(Vec{p[0],p[1],p[2]});
            }
            for (const auto &pose : poses) AddHull(collision,pose,points);
        }
    }
}

void Model(World &world, Reader &input)
{
    int count = input.count(65536), parts = input.count(4096);
    size_t first = world.placements.size();
    for (int i = 0; i < count; ++i) world.placements.push_back(ReadPlacement(input));
    world.props += count;
    for (int part = 0; part < parts; ++part)
    {
        int texture = input.count(world.textures.size()+2);
        int size = input.count(1000000), length = input.count(6000000);
        size_t base = world.propVertices.size();
        if (!size || !count || !length || length%3 || base+size > 4000000 ||
            world.propIndices.size()+length > 16000000)
            throw std::runtime_error("Invalid prop geometry");
        world.propBatches.push_back({world.propIndices.size(),size_t(length),first,size_t(count),
                                     size_t(std::max(0,texture-2))});
        for (int i = 0; i < size; ++i)
        {
            auto v = input.read<std::array<float,8>>();
            world.propVertices.push_back({{v[0],v[1],v[2]},{v[3],v[4],v[5]},{},{v[6],v[7]},{-2,0,0,texture}});
        }
        for (int i = 0; i < length; ++i)
            world.propIndices.push_back(uint32_t(base+input.count(size-1)));
    }
}
}

void LoadAssets(World &world, const char *path)
{
    LoadHulls(world.collision,path);
    Reader input{std::ifstream(std::filesystem::path(path).replace_extension(".pack"),std::ios::binary)};
    if (!input.file) return;
    if (input.read<uint32_t>() != 0x31504d4d) throw std::runtime_error("Invalid asset pack");
    int materials = input.count(65536), textures = input.count(4096), models = input.count(65536);
    for (int i = 0; i < materials; ++i) world.materials.push_back(input.count(textures+2));
    for (int i = 0; i < textures; ++i) world.textures.push_back(Decode(input));
    for (int i = 0; i < models; ++i) Model(world,input);
}
