#include "../Source/World/World.hpp"
#include <cstdio>
#include <cmath>
#include <stdexcept>

int main(int argc,char **argv)
{
    bool valid = argc>1;
    for (int i=1;i<argc;++i)
    {
        try
        {
            auto world = LoadWorld(argv[i]);
            size_t triangles = 0;
            for (auto batch : world.propBatches)
            {
                if (batch.index+batch.length > world.propIndices.size() ||
                    batch.first+batch.count > world.placements.size() || batch.texture > world.textures.size())
                    throw std::runtime_error("Invalid prop batch");
                triangles += batch.length/3*batch.count;
            }
            for (auto index : world.propIndices)
                if (index >= world.propVertices.size()) throw std::runtime_error("Invalid prop vertex");
            for (auto &v : world.propVertices)
                if (!std::isfinite(simd_length(v.position)) || !std::isfinite(simd_length(v.surface)))
                    throw std::runtime_error("Invalid prop coordinates");
            printf("%zu textures %zu placements %zu prop triangles ",world.textures.size(),world.props,triangles);
            auto feet = world.spawn.position - Vec{0,0,64};
            bool blocked = world.collision.sweep(feet,Vec{}).inside;
            float drop = world.collision.sweep(feet,Vec{0,0,-4096}).fraction * 4096;
            printf("%s %zu triangles %zu brushes %zu triggers %.0f %.0f %.0f drop %.1f %s\n",argv[i],
                   world.vertices.size()/3,world.collision.solids.size(),world.logic.zones.size(),
                   feet.x,feet.y,feet.z,drop,blocked ? "blocked" : "clear");
            if (world.collision.solids.empty() || blocked || !std::isfinite(simd_length(feet))) valid=false;
        }
        catch (const std::exception &error)
        {
            fprintf(stderr,"%s: %s\n",argv[i],error.what());
            valid=false;
        }
        fflush(stdout);
    }
    return valid ? 0 : 1;
}
