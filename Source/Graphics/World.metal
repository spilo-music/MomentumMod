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

struct Placement
{
    float3 origin;
    float3x3 rotation;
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
                      constant View &view [[buffer(1)]], uint instance [[instance_id]],
                      const device Placement *placements [[buffer(2)]])
{
    Vertex v = mesh[index];
    if (v.tile.x == -2)
    {
        Placement pose = placements[instance];
        v.position = pose.origin + pose.rotation * v.position;
        float3 normal = pose.rotation * v.color;
        v.color = float3(.64 + .5 * max(0.f,dot(normal,float3(.36,-.48,.8))));
    }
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

fragment float4 Shade(Output in [[stage_in]], const device float *lights [[buffer(0)]],
                      constant float2 &environment [[buffer(1)]],
                      texture2d<float> diffuse [[texture(0)]])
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
    if (in.tile.w >= 3)
    {
        constexpr sampler tiled(address::repeat, filter::linear, mip_filter::linear);
        float4 texel = diffuse.sample(tiled, in.surface);
        if (texel.a < .4) discard_fragment();
        color = texel.rgb * in.color * value;
    }
    color = mix(color, float3(.54,.69,.79), smoothstep(900., 13000., in.distance) * .68);
    float opacity = 1;
    if (in.tile.w == 2)
    {
        float side = abs(fract(in.surface.x / 32.) - .5) * 32.;
        float rung = abs(fract(in.surface.y / 8.) - .5) * 8.;
        if (side > 15 || (side < 12 && rung > .85)) discard_fragment();
        float bevel = smoothstep(.5,.85,rung);
        float3 metal = mix(float3(.29,.34,.39),float3(.08,.11,.14),bevel);
        color = (side < 12 ? metal : float3(.94,.48,.06)) * min(1.,value);
    }
    if (in.tile.w == 1)
    {
        float2 p = in.surface * .012;
        float t = environment.y;
        float crest = sin(p.x + sin(p.y + t) + t) * cos(p.y * 1.8 - t);
        color = mix(float3(.005,.16,.29),float3(.09,.54,.66),.5 + .4 * crest);
        opacity = .62 + .1 * crest;
    }
    if (environment.x > .5)
    {
        float fog = 1 - exp(-.005 * in.distance);
        color = mix(color * float3(.55,.89,.95),float3(.04,.31,.39),fog);
    }
    return float4(color, opacity);
}
