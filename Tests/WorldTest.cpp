#include "../Source/World/World.hpp"
#include <cassert>
#include <cmath>
#include <cstdio>

int main(int argc, char **argv)
{
    assert(argc == 2);
    auto world = LoadWorld(argv[1]);
    assert(simd_distance(world.spawn.position, Vec{-352,608,1324}) < .01f);
    assert(world.spawn.yaw == 180);
    assert(world.destinations.size() == 17);
    assert(world.vertices.size() > 9000 && world.vertices.size() % 3 == 0);
    for (auto v : world.vertices)
        assert(std::isfinite(simd_length(v.position)));
    printf("%zu triangles, %zu light samples\n", world.vertices.size()/3, world.lighting.size());
}
