#include "PracticeTest.hpp"
#include "TraversalTest.hpp"
#include "TriggerTest.hpp"
#include "../Source/World/World.hpp"
#include "../Source/Physics/Movement.hpp"
#include <cassert>
#include <cmath>
#include <cstdio>
#include <filesystem>

void TestAssets(const World &level, const char *path)
{
    for (auto &texture : level.textures)
        assert(texture.pixels.size() == size_t(texture.width)*texture.height*4);
    for (size_t i = 0; i < level.vertices.size(); ++i)
    {
        auto &v = level.vertices[i];
        assert(std::isfinite(simd_length(v.position)));
        assert(std::isfinite(simd_length(v.surface)));
        assert(v.tile.w >= 0 && v.tile.w <= int(level.textures.size())+2);
        assert(v.tile.w == level.vertices[i-i%3].tile.w);
    }
    auto map = std::filesystem::path(path).stem();
    if (map == "ShaderTest" && getenv("TestShaderAssets"))
    {
        assert(level.props == 74);
        assert(level.textures.size() >= 25);
        size_t vertices = level.vertices.size();
        for (auto batch : level.propBatches) vertices += batch.length*batch.count;
        assert(vertices > 100000 && level.placements.size() == 74);
        for (auto index : level.propIndices) assert(index < level.propVertices.size());
    }
    if (map == "TriggerTests" && getenv("TestTriggerAssets"))
    {
        assert(level.overlays >= 56);
        int doorVertices = 0;
        for (auto &v : level.vertices)
        {
            if (v.tile.w < 3 || v.tile.x >= 0) continue;
            auto p = v.position;
            if (p.y < 868 || p.y > 980 || p.z < 1248 || p.z > 1376) continue;
            if (std::abs(p.x + 727.75f) < .01f) ++doorVertices;
            assert(std::abs(p.x + 703.75f) > .01f);
        }
        assert(doorVertices >= 6);
        assert(!level.textures.empty());
    }
}

Solid Box(Vec low, Vec high)
{
    Solid result{low,high,{}};
    for (int i = 0; i < 3; ++i)
    {
        Vec n{};
        n[i] = 1;
        result.planes.push_back({n,high[i]});
        result.planes.push_back({-n,-low[i]});
    }
    return result;
}

void TestSteps()
{
    Collision world;
    world.solids.push_back(Box(Vec{-500,-500,-50},Vec{500,500,0}));
    world.solids.push_back(Box(Vec{50,-500,0},Vec{200,500,18}));
    world.solids.push_back(Box(Vec{164,-500,18},Vec{165,500,90}));
    Player p{Vec{0,0,.03125f},Vec{260,0,0},true};
    for (int i = 0; i < 80; ++i) p.tick(world, Mode::Bhop, {Vec{1,0,0}});
    assert(p.feet.x > 147.9f && p.feet.x < 148 && p.feet.z >= 18 && p.grounded);
    p.tick(world, Mode::Bhop, {Vec{},false,true});
    assert(p.crouched);
    world.solids.push_back(Box(Vec{110,-50,70},Vec{164,50,100}));
    p.tick(world, Mode::Bhop, {});
    assert(p.crouched);
    world.solids.pop_back();
    p.tick(world, Mode::Bhop, {});
    assert(!p.crouched);
    Player fast{Vec{0,0,20},Vec{50000,0,0}};
    fast.tick(world, Mode::Bhop, {});
    assert(fast.feet.x < 148 && fast.feet.x > 147 && fast.velocity.x == 0);
}

void TestCollision(const Collision &world)
{
    Vec start{-352,608,1260};
    Hit floor = world.sweep(start, Vec{0,0,-1000});
    assert(floor.normal.z == 1 && std::abs(1260 - floor.fraction*1000 - 1248) < .04);
    assert(world.sweep(Vec{-352,608,1242},Vec{}).inside);
    Hit wall = world.sweep(start, Vec{-5000,0,0});
    assert(wall.normal.x == 1 && wall.fraction < .1);
    Hit roof = world.sweep(start, Vec{0,0,500});
    assert(roof.normal.z == -1);
}

void TestBhop(const Collision &world)
{
    Player p{Vec{6230,-3800,290}};
    for (int i = 0; i < 20; ++i) p.tick(world, Mode::Bhop, {});
    assert(p.grounded);
    Controls run{Vec{1,0,0}};
    for (int i = 0; i < 50; ++i) p.tick(world,Mode::Bhop,run);
    assert(std::abs(p.speed()-260) < .01);
    float base = p.feet.z, top = base;
    int jumps = 0;
    run.jump = true;
    for (int i = 0; i < 300; ++i)
    {
        bool ground = p.grounded;
        p.tick(world,Mode::Bhop,run);
        if (ground && p.velocity.z > 0) ++jumps;
        top = std::max(top,p.feet.z);
        assert(std::abs(p.speed()-260) < .01);
        assert(!world.sweep(p.feet,Vec{}).inside);
    }
    printf("Bhop: %d jumps, %.2f apex, %.1f u/s\n", jumps,top-base,p.speed());
    assert(jumps >= 4 && top-base > 55 && top-base < 59);
    Player strafe{Vec{-352,608,1400},Vec{260,0,0}};
    strafe.tick(world,Mode::Bhop,{Vec{0,1,0}});
    assert(std::abs(strafe.velocity.y-30) < .001 && strafe.speed() > 260);
}

void TestSurf(const Collision &world)
{
    Player p{Vec{1110,-3860,-935},Vec{0,400,0}};
    int contacts = 0;
    for (int i = 0; i < 45; ++i)
    {
        p.tick(world,Mode::Surf,{Vec{1,0,0}});
        if (p.surfing) ++contacts;
        assert(!p.grounded && !world.sweep(p.feet,Vec{}).inside);
    }
    printf("Surf: %d contacts, %.2f %.2f %.2f, %.1f u/s\n",contacts,p.feet.x,p.feet.y,p.feet.z,p.speed());
    assert(contacts > 15 && p.feet.y > -3600 && p.velocity.y > 399);
}

int main(int argc, char **argv)
{
    setbuf(stdout,nullptr);
    assert(argc >= 2);
    for (int i = 2; i < argc; ++i)
    {
        auto level = LoadWorld(argv[i]);
        TestAssets(level,argv[i]);
        Player p{level.spawn.position - Vec{0,0,64}};
        assert(!level.vertices.empty() && level.vertices.size()%3 == 0);
        assert(!level.lighting.empty() && !level.collision.solids.empty());
        for (int tick = 0; tick < 100; ++tick) p.tick(level.collision,Mode::Bhop,{});
        printf("%s: %zu triangles, spawn %.1f %.1f %.1f\n",argv[i],level.vertices.size()/3,p.feet.x,p.feet.y,p.feet.z);
        assert(p.grounded && !level.collision.sweep(p.feet,Vec{}).inside);
    }
    auto world = LoadWorld(argv[1]);
    assert(simd_distance(world.spawn.position, Vec{-352,608,1324}) < .01f);
    assert(world.spawn.yaw == 180);
    assert(world.destinations.size() == 17);
    assert(world.vertices.size() > 9000 && world.vertices.size() % 3 == 0);
    TestAssets(world,argv[1]);
    TestPortals(world);
    TestRoutes(world);
    TestZones(world);
    TestZoneMovement(world);
    TestTraversal(world);
    TestPractice(world);
    TestSteps();
    TestCollision(world.collision);
    TestBhop(world.collision);
    TestSurf(world.collision);
    printf("%zu triangles, %zu light samples\n", world.vertices.size()/3, world.lighting.size());
}
