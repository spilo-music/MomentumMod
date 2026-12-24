#pragma once
#include "../Physics/Collision.hpp"
#include <vector>
#include <cstdint>



struct Vertex
{
    Vec position;
    Vec color;
    simd_float2 light;
    simd_float2 surface;
    simd_int4 tile;
};

struct Destination
{
    Vec position;
    float yaw;
};

struct World
{
    Collision collision;
    Destination spawn{};
    std::vector<Destination> destinations;
    std::vector<Vertex> vertices;
    std::vector<float> lighting;
};

World LoadWorld(const char *path);
