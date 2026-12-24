#include "../Source/World/World.hpp"
#include <cstdio>
#include <cmath>
#include <filesystem>
#include <stdexcept>

void TestBoreas(const World &world)
{
    Session session;
    Player player{world.spawn.position - Vec{0,0,64}};
    float yaw = world.spawn.yaw * float(M_PI/180), pitch = 0;
    int contacts = 0;
    for (int tick = 0; tick < 320; ++tick)
    {
        Controls input{};
        if (tick > 80) input.wish = Vec{cosf(yaw),sinf(yaw),0};
        session.tick(world.logic,world.collision,player,Mode::Surf,input,yaw,pitch);
        if (tick >= 50 && tick <= 150 && (!player.grounded || fabsf(player.feet.z-14736) > .1f))
            throw std::runtime_error("Missed the Boreas start deck");
        if (tick >= 210 && tick <= 270 && player.surfing) ++contacts;
    }
    if (contacts < 30 || !player.grounded || fabsf(player.feet.z-14736) > .1f)
        throw std::runtime_error("Boreas ramp or return teleport failed");
    auto hit = world.collision.sweep(Vec{250,-14000,3300},Vec{0,0,-1600});
    if (fabsf(hit.normal.z-.625f) > .005f || fabsf(3300-1600*hit.fraction-2766) > 1)
        throw std::runtime_error("Missed rotated player clip");
    printf("Boreas deck, %d surf contacts, teleport and rotated clip passed\n",contacts);
}

int main(int argc,char **argv)
{
    bool valid = argc>1;
    for (int i=1;i<argc;++i)
    {
        try
        {
            auto world = LoadWorld(argv[i]);
            if (std::filesystem::path(argv[i]).stem() == "SurfBoreas") TestBoreas(world);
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
