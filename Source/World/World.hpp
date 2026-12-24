#pragma once
#include <simd/simd.h>
#include <vector>
#include <cstdint>

using Vec = simd_float3;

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
    Destination spawn{};
    std::vector<Destination> destinations;
    std::vector<Vertex> vertices;
    std::vector<float> lighting;
};

World LoadWorld(const char *path);
