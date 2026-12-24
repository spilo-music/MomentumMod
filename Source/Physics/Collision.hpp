#pragma once
#include <simd/simd.h>
#include <vector>

using Vec = simd_float3;

struct Plane
{
    Vec normal;
    float distance;
};

struct Solid
{
    Vec minimum, maximum;
    std::vector<Plane> planes;
};

struct Hit
{
    float fraction = 1;
    Vec normal{};
    bool inside = false;
};

struct Collision
{
    std::vector<Solid> solids;
    void addTriangle(Vec a, Vec b, Vec c);
    Hit sweep(Vec feet, Vec delta, float height = 62) const;
};
