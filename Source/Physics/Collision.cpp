#include "Collision.hpp"
#include <algorithm>
#include <cmath>

void Collision::addTriangle(Vec a, Vec b, Vec c)
{
    Solid solid{simd_min(a, simd_min(b,c)), simd_max(a, simd_max(b,c)), {}};
    auto axis = [&](Vec direction)
    {
        if (simd_length_squared(direction) < 1e-10f) return;
        Vec n = simd_normalize(direction);
        float x = simd_dot(n,a), y = simd_dot(n,b), z = simd_dot(n,c);
        solid.planes.push_back({n, std::max({x,y,z})});
        solid.planes.push_back({-n, -std::min({x,y,z})});
    };
    axis(simd_cross(b-a,c-a));
    if (solid.planes.empty()) return;
    for (Vec unit : {Vec{1,0,0}, Vec{0,1,0}, Vec{0,0,1}})
    {
        axis(unit);
        for (Vec edge : {b-a,c-b,a-c}) axis(simd_cross(unit,edge));
    }
    solids.push_back(std::move(solid));
}

bool Collision::submerged(Vec point) const
{
    for (const auto &pool : water)
    {
        if (simd_any(point < pool.minimum) || simd_any(point > pool.maximum)) continue;
        if (std::all_of(pool.planes.begin(),pool.planes.end(),[&](const Plane &plane)
        {
            return simd_dot(point,plane.normal) <= plane.distance;
        })) return true;
    }
    return false;
}

Hit Collision::sweep(Vec feet, Vec delta, float height) const
{
    constexpr float padding = .03125f;
    Vec half{16,16,height*.5f};
    Vec start = feet + Vec{0,0,half.z};
    Vec low = simd_min(start, start+delta) - half;
    Vec high = simd_max(start, start+delta) + half;
    Hit result;
    for (const auto &solid : solids)
    {
        if (simd_any(high < solid.minimum) || simd_any(low > solid.maximum)) continue;
        float enter = -1, leave = 1;
        Vec normal{};
        bool outside = false, skip = false;
        for (auto plane : solid.planes)
        {
            Vec n = plane.normal;
            float depth = simd_dot(n,start) - plane.distance - simd_dot(simd_abs(n),half);
            float motion = simd_dot(n,delta);
            if (depth >= -.0005f)
            {
                outside = true;
                if (motion >= 0 || depth + motion > 0)
                {
                    skip = true;
                    break;
                }
                float time = std::max(0.f, (padding-depth)/motion);
                if (time > enter)
                {
                    normal = n;
                    enter = time;
                }
            }
            else if (motion > 0) leave = std::min(leave, -depth/motion);
        }
        if (skip) continue;
        if (!outside) return {0,{},true};
        if (enter >= 0 && enter < leave && enter < result.fraction)
            result = {enter,normal,false,solid.ladder};
    }
    return result;
}
