#pragma once
#include "../Gameplay/Triggers.hpp"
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

struct Texture
{
    int width, height;
    std::vector<uint8_t> pixels;
};

struct Placement
{
    Vec origin;
    simd_float3x3 rotation;
};

struct PropBatch
{
    size_t index, length, first, count, texture;
};

struct World
{
    Collision collision;
    Logic logic;
    Destination spawn{};
    std::vector<Destination> destinations;
    std::vector<Vertex> vertices;
    std::vector<float> lighting;
    std::vector<Texture> textures;
    std::vector<int> materials;
    std::vector<Placement> placements;
    std::vector<Vertex> propVertices;
    std::vector<uint32_t> propIndices;
    std::vector<PropBatch> propBatches;
    size_t props = 0;
    size_t overlays = 0;

    int surface(int material) const
    {
        return size_t(material) < materials.size() ? materials[material] : 0;
    }
};

void LoadAssets(World &world, const char *path);
World LoadWorld(const char *path);
