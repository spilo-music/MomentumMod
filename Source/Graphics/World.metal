#include <metal_stdlib>
using namespace metal;

struct Vertex
{
    float3 position;
    float3 color;
    float2 light;
    float2 surface;
    int4 tile;
};

struct View
{
    float3 eye;
    float3 forward;
    float3 right;
    float3 up;
};

struct Output
{
    float4 position [[position]];
    float3 color;
    float2 light;
    float2 surface;
    int4 tile [[flat]];
    float distance;
};

vertex Output Project(uint index [[vertex_id]], const device Vertex *mesh [[buffer(0)]],
                      constant View &view [[buffer(1)]])
{
    Vertex v = mesh[index];
    float3 p = v.position - view.eye;
    float depth = dot(p, view.forward);
    float4 clip = float4(dot(p, view.right), dot(p, view.up), depth - 1.0, depth);
    return {clip, v.color, v.light, v.surface, v.tile, length(p)};
}

float Grid(float2 uv)
{
    float2 width = max(fwidth(uv), float2(.0001));
    float2 edge = abs(fract(uv + .5) - .5) / width;
    return (1 - smoothstep(.2, 1.05, min(edge.x, edge.y))) * (1 - smoothstep(.1, .48, max(width.x, width.y)));
}

fragment float4 Shade(Output in [[stage_in]], const device float *lights [[buffer(0)]])
{
    float value = .85;
    if (in.tile.x >= 0)
    {
        int2 limit = in.tile.yz - 1;
        float2 uv = clamp(in.light, float2(0), float2(limit));
        int2 a = int2(uv), b = min(a + 1, limit);
        int row = in.tile.x + a.y * in.tile.y;
        int next = in.tile.x + b.y * in.tile.y;
        float2 t = fract(uv);
        float brightness = mix(mix(lights[row+a.x], lights[row+b.x], t.x),
                               mix(lights[next+a.x], lights[next+b.x], t.x), t.y);
        value = .32 + .95 * sqrt(brightness / (brightness + 65));
    }
    float3 color = in.color * value * (1 - .22 * Grid(in.surface / 128) - .08 * Grid(in.surface / 32));
    color = mix(color, float3(.54,.69,.79), smoothstep(900., 13000., in.distance) * .68);
    return float4(color, 1);
}
