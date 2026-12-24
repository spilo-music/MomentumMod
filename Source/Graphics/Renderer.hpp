#pragma once
#import <MetalKit/MetalKit.h>
#include "../World/World.hpp"

struct Camera
{
    Vec position;
    float yaw, pitch;
    bool underwater = false;
    Vec forward() const;
    Vec right() const;
};

class Renderer
{
    id<MTLCommandQueue> queue;
    id<MTLRenderPipelineState> pipeline;
    id<MTLDepthStencilState> depth;
    id<MTLBuffer> mesh, light;
    NSUInteger count;

public:
    Renderer(id<MTLDevice> device, const World &world);
    void draw(MTKView *view, Camera camera, NSString *capture);
};
