#include "../Graphics/Renderer.hpp"
#include <algorithm>
#include <array>
#include <memory>

@interface FlightView : MTKView <NSWindowDelegate>
- (void)prepare;
@end

@implementation FlightView
{
    std::unique_ptr<Renderer> renderer;
    Camera camera;
    std::vector<Camera> locations;
    size_t location;
    std::array<bool, 128> keys;
    double last;
    BOOL captured;
    NSString *capture;
}

- (void)prepare
{
    auto path = [NSBundle.mainBundle pathForResource:@"TriggerTests" ofType:@"bsp"];
    if (!path) throw std::runtime_error("TriggerTests.bsp missing");
    auto world = LoadWorld(path.fileSystemRepresentation);
    renderer = std::make_unique<Renderer>(self.device, world);
    auto addLocation = [&](Destination point)
    {
        locations.push_back({point.position, point.yaw * float(M_PI / 180), 0});
    };
    addLocation(world.spawn);
    for (auto point : world.destinations)
        if (simd_distance(point.position, world.spawn.position) > 32) addLocation(point);
    camera = locations.front();
    self.depthStencilPixelFormat = MTLPixelFormatDepth32Float;
    self.clearColor = MTLClearColorMake(.54, .69, .79, 1);
    self.preferredFramesPerSecond = 120;
    capture = NSProcessInfo.processInfo.environment[@"MomentumCapture"];
    if (capture)
    {
        auto index = NSProcessInfo.processInfo.environment[@"MomentumLocation"].integerValue;
        camera = locations.at(size_t(index));
    }
    self.framebufferOnly = !capture;
    self.window.delegate = self;
    [self.window makeFirstResponder:self];
    [self setFlight:NO];
}

- (BOOL)acceptsFirstResponder { return YES; }
- (BOOL)acceptsFirstMouse:(NSEvent *)event { return YES; }

- (void)setFlight:(BOOL)enabled
{
    if (captured != enabled)
    {
        captured = enabled;
        CGAssociateMouseAndMouseCursorPosition(!enabled);
        if (enabled) [NSCursor hide];
        else [NSCursor unhide];
    }
    keys.fill(false);
    self.window.acceptsMouseMovedEvents = enabled;
    self.window.title = enabled ? @"Momentum  ·  TriggerTests     |     WASD   Move     Q / E   Down / Up     Tab   Next     Shift   Fast     R   Reset     Esc   Release"
                                : @"Momentum  ·  TriggerTests     |     Click to fly     ·     WASD + Mouse     ·     Tab   Next area";
}

- (void)windowDidResignKey:(NSNotification *)note { [self setFlight:NO]; }
- (void)windowWillClose:(NSNotification *)note { [self setFlight:NO]; [NSApp terminate:nil]; }
- (void)mouseDown:(NSEvent *)event { [self.window makeFirstResponder:self]; [self setFlight:YES]; }
- (void)mouseDragged:(NSEvent *)event { [self mouseMoved:event]; }

- (void)mouseMoved:(NSEvent *)event
{
    if (!captured) return;
    camera.yaw -= float(event.deltaX) * .0024f;
    camera.pitch = std::clamp(camera.pitch - float(event.deltaY) * .0024f, -1.565f, 1.565f);
}

- (void)keyDown:(NSEvent *)event
{
    if (event.keyCode == 53) [self setFlight:NO];
    else if (event.keyCode == 15 || event.keyCode == 48)
    {
        if (event.isARepeat) return;
        size_t step = (event.modifierFlags & NSEventModifierFlagShift) ? locations.size() - 1 : 1;
        location = event.keyCode == 15 ? 0 : (location + step) % locations.size();
        camera = locations[location];
    }
    else if (event.keyCode < keys.size()) keys[event.keyCode] = true;
}

- (void)keyUp:(NSEvent *)event
{
    if (event.keyCode < keys.size()) keys[event.keyCode] = false;
}

- (void)drawRect:(NSRect)rect
{
    if (!renderer) return;
    double now = CACurrentMediaTime();
    float delta = std::min(now - last, .05);
    last = now;
    Vec direction = camera.forward() * float(keys[13] - keys[1])
                  + camera.right() * float(keys[2] - keys[0])
                  + Vec{0,0,float((keys[14] || keys[49]) - keys[12])};
    float speed = (NSEvent.modifierFlags & NSEventModifierFlagShift) ? 1600 : 360;
    if (simd_length(direction) > 0) camera.position += simd_normalize(direction) * speed * delta;
    renderer->draw(self, camera, capture);
}
@end

int main()
{
    @autoreleasepool
    {
        auto app = [NSApplication sharedApplication];
        [app setActivationPolicy:NSApplicationActivationPolicyRegular];
        auto menu = [NSMenu new];
        auto item = [menu addItemWithTitle:@"Momentum" action:nil keyEquivalent:@""];
        item.submenu = [NSMenu new];
        [item.submenu addItemWithTitle:@"Quit Momentum" action:@selector(terminate:) keyEquivalent:@"q"];
        app.mainMenu = menu;
        auto style = NSWindowStyleMaskTitled | NSWindowStyleMaskClosable | NSWindowStyleMaskResizable | NSWindowStyleMaskMiniaturizable;
        NSRect bounds = NSMakeRect(0,0,1280,720);
        auto window = [[NSWindow alloc] initWithContentRect:bounds styleMask:style backing:NSBackingStoreBuffered defer:NO];
        window.releasedWhenClosed = NO;
        window.minSize = NSMakeSize(640, 360);
        try
        {
            auto device = MTLCreateSystemDefaultDevice();
            if (!device) throw std::runtime_error("Metal device unavailable");
            auto view = [[FlightView alloc] initWithFrame:bounds device:device];
            window.contentView = view;
            [view prepare];
        }
        catch (const std::exception &error)
        {
            NSLog(@"%s",error.what());
            if (!getenv("MomentumCapture"))
            {
                auto alert = [NSAlert new];
                alert.messageText = @"Momentum could not start";
                alert.informativeText = @(error.what());
                [alert runModal];
            }
            return 1;
        }
        [window center];
        [window makeKeyAndOrderFront:nil];
        [app activateIgnoringOtherApps:YES];
        [app run];
    }
}
