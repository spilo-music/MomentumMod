#include "../Source/World/World.hpp"
#include "../Source/Physics/Movement.hpp"
#include <cassert>
#include <cmath>
#include <cstdio>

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
    assert(argc == 2);
    auto world = LoadWorld(argv[1]);
    assert(simd_distance(world.spawn.position, Vec{-352,608,1324}) < .01f);
    assert(world.spawn.yaw == 180);
    assert(world.destinations.size() == 17);
    assert(world.vertices.size() > 9000 && world.vertices.size() % 3 == 0);
    for (auto v : world.vertices)
        assert(std::isfinite(simd_length(v.position)));
    TestCollision(world.collision);
    TestBhop(world.collision);
    TestSurf(world.collision);
    printf("%zu triangles, %zu light samples\n", world.vertices.size()/3, world.lighting.size());
}
