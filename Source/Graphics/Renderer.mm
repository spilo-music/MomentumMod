#include "Renderer.hpp"
#include <cmath>
#include <stdexcept>

Vec Camera::forward() const
{
    return {cosf(yaw)*cosf(pitch), sinf(yaw)*cosf(pitch), sinf(pitch)};
}

Vec Camera::right() const
{
    return {sinf(yaw), -cosf(yaw), 0};
}

Renderer::Renderer(id<MTLDevice> device, const World &world)
{
    static_assert(sizeof(Vertex) == 64);
    queue = [device newCommandQueue];
    NSError *error = nil;
    auto path = [NSBundle.mainBundle pathForResource:@"World" ofType:@"metal"];
    auto source = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:&error];
    if (!source) throw std::runtime_error("Shader source missing");
    auto library = [device newLibraryWithSource:source options:nil error:&error];
    if (!library) throw std::runtime_error(error.localizedDescription.UTF8String);
    auto descriptor = [MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction = [library newFunctionWithName:@"Project"];
    descriptor.fragmentFunction = [library newFunctionWithName:@"Shade"];
    descriptor.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    descriptor.colorAttachments[0].blendingEnabled = YES;
    descriptor.colorAttachments[0].sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
    descriptor.colorAttachments[0].destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    descriptor.depthAttachmentPixelFormat = MTLPixelFormatDepth32Float;
    pipeline = [device newRenderPipelineStateWithDescriptor:descriptor error:&error];
    if (!pipeline) throw std::runtime_error(error.localizedDescription.UTF8String);
    auto z = [MTLDepthStencilDescriptor new];
    z.depthCompareFunction = MTLCompareFunctionLess;
    z.depthWriteEnabled = YES;
    depth = [device newDepthStencilStateWithDescriptor:z];
    auto count = world.vertices.size();
    textures = [NSMutableArray array];
    auto upload = [queue commandBuffer];
    auto blit = [upload blitCommandEncoder];
    auto addTexture = [&](const Texture &image)
    {
        auto descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                             width:image.width height:image.height mipmapped:YES];
        descriptor.usage = MTLTextureUsageShaderRead;
        auto texture = [device newTextureWithDescriptor:descriptor];
        if (!texture) throw std::runtime_error("Texture allocation failed");
        [texture replaceRegion:MTLRegionMake2D(0,0,image.width,image.height) mipmapLevel:0
                     withBytes:image.pixels.data() bytesPerRow:image.width*4];
        if (texture.mipmapLevelCount > 1) [blit generateMipmapsForTexture:texture];
        [textures addObject:texture];
    };
    addTexture({1,1,{255,255,255,255}});
    for (auto &image : world.textures) addTexture(image);
    [blit endEncoding];
    [upload commit];
    for (NSUInteger i = 0; i < count; i += 3)
    {
        NSUInteger texture = std::max(0,world.vertices[i].tile.w-2);
        if (batches.empty() || batches.back().texture != texture)
            batches.push_back({i,0,texture});
        batches.back().length += 3;
    }
    propBatches = world.propBatches;
    if (!propBatches.empty())
    {
        props = [device newBufferWithBytes:world.propVertices.data() length:world.propVertices.size()*sizeof(Vertex)
                                   options:MTLResourceStorageModeShared];
        indices = [device newBufferWithBytes:world.propIndices.data() length:world.propIndices.size()*sizeof(uint32_t)
                                     options:MTLResourceStorageModeShared];
        placements = [device newBufferWithBytes:world.placements.data() length:world.placements.size()*sizeof(Placement)
                                        options:MTLResourceStorageModeShared];
        if (!props || !indices || !placements) throw std::runtime_error("Metal prop allocation failed");
    }
    mesh = [device newBufferWithBytes:world.vertices.data() length:count*sizeof(Vertex) options:MTLResourceStorageModeShared];
    light = [device newBufferWithBytes:world.lighting.data() length:world.lighting.size()*sizeof(float) options:MTLResourceStorageModeShared];
    if (!queue || !depth || !mesh || !light) throw std::runtime_error("Metal allocation failed");
}

void Renderer::draw(MTKView *view, Camera camera, NSString *capture)
{
    auto pass = view.currentRenderPassDescriptor;
    auto drawable = view.currentDrawable;
    if (!pass || !drawable) return;
    auto command = [queue commandBuffer];
    auto encoder = [command renderCommandEncoderWithDescriptor:pass];
    float aspect = float(view.drawableSize.width / view.drawableSize.height);
    float zoom = 1.45f / tanf(float([NSUserDefaults.standardUserDefaults doubleForKey:@"Fov"] ?: 90)*float(M_PI/360));
    Vec basis[] = {camera.position, camera.forward(), camera.right() * (zoom / aspect),
                   simd_cross(camera.right(), camera.forward()) * zoom};
    [encoder setRenderPipelineState:pipeline];
    [encoder setDepthStencilState:depth];
    [encoder setVertexBuffer:mesh offset:0 atIndex:0];
    Placement identity{{},matrix_identity_float3x3};
    [encoder setVertexBytes:&identity length:sizeof(identity) atIndex:2];
    [encoder setVertexBytes:basis length:sizeof(basis) atIndex:1];
    [encoder setFragmentBuffer:light offset:0 atIndex:0];
    simd_float2 environment{camera.underwater ? 1.f : 0.f, capture ? 0.f : float(fmod(CACurrentMediaTime(),4096.))};
    [encoder setFragmentBytes:&environment length:sizeof(environment) atIndex:1];
    for (auto batch : batches)
    {
        [encoder setFragmentTexture:textures[batch.texture] atIndex:0];
        [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:batch.start vertexCount:batch.length];
    }
    if (!propBatches.empty())
    {
        [encoder setVertexBuffer:props offset:0 atIndex:0];
        for (auto batch : propBatches)
        {
            [encoder setVertexBuffer:placements offset:batch.first*sizeof(Placement) atIndex:2];
            [encoder setFragmentTexture:textures[batch.texture] atIndex:0];
            [encoder drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:batch.length
                                 indexType:MTLIndexTypeUInt32 indexBuffer:indices
                         indexBufferOffset:batch.index*sizeof(uint32_t) instanceCount:batch.count];
        }
    }
    [encoder endEncoding];
    id<MTLBuffer> pixels = nil;
    auto width = drawable.texture.width, height = drawable.texture.height;
    NSUInteger stride = (width * 4 + 255) & ~255UL;
    if (capture)
    {
        pixels = [view.device newBufferWithLength:stride*height options:MTLResourceStorageModeShared];
        auto copy = [command blitCommandEncoder];
        [copy copyFromTexture:drawable.texture sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
                   sourceSize:MTLSizeMake(width,height,1) toBuffer:pixels destinationOffset:0
       destinationBytesPerRow:stride destinationBytesPerImage:stride*height];
        [copy endEncoding];
    }
    [command presentDrawable:drawable];
    [command commit];
    if (capture)
    {
        [command waitUntilCompleted];
        if (command.error) exit(2);
        auto image = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:nil pixelsWide:width pixelsHigh:height
            bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
            bytesPerRow:stride bitsPerPixel:32];
        memcpy(image.bitmapData, pixels.contents, stride*height);
        for (NSUInteger i = 0; i < stride*height; i += 4)
            std::swap(image.bitmapData[i], image.bitmapData[i+2]);
        auto png = [image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
        exit([png writeToFile:capture atomically:YES] ? 0 : 3);
    }
}
