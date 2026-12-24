#include "../Graphics/Renderer.hpp"
#include "../Physics/Movement.hpp"
#include <algorithm>
#include <array>
#include <memory>

@interface GameView : MTKView <NSWindowDelegate>
- (void)prepare;
@end

@implementation GameView
{
    std::unique_ptr<Renderer> renderer;
    Camera camera;
    Collision collision;
    Logic logic;
    Session session;
    Player player;
    Mode mode;
    double accumulator, nextTitle;
    int practice;
    bool flying, waiting, jumpPressed;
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
    collision = std::move(world.collision);
    logic = std::move(world.logic);
    self.depthStencilPixelFormat = MTLPixelFormatDepth32Float;
    self.clearColor = MTLClearColorMake(.54, .69, .79, 1);
    self.preferredFramesPerSecond = 120;
    capture = NSProcessInfo.processInfo.environment[@"MomentumCapture"];
    if (capture)
    {
        auto index = NSProcessInfo.processInfo.environment[@"MomentumLocation"].integerValue;
        location = size_t(index);
        practice = int(NSProcessInfo.processInfo.environment[@"MomentumPractice"].integerValue);
    }
    [self resetPlayer];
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
    jumpPressed = false;
    [self updateTitle];
}

- (void)updateTitle
{
    NSString *profile = flying ? @"Fly" : mode == Mode::Bhop ? @"Bhop" : @"Surf";
    NSString *state = flying ? @"Q / E   Down / Up" : waiting ? @"Hold D to launch" :
        player.climbing() ? @"Ladder" : player.exitTime > 0 ? @"Water jump" :
        player.water == Immersion::Eyes ? @"Underwater" : player.water == Immersion::Waist ? @"Swimming" :
        player.water == Immersion::Feet ? @"Wading" : player.surfing ? @"On ramp" : player.grounded ? @"Ground" : @"Air";
    NSString *hint = captured ? @"R   Retry     V   Fly     Esc   Release" : @"Click to look     1 Bhop   2 Surf   3 Water   4 / 5 Ladders";
    auto status = session.status();
    if (!status.empty()) hint = [NSString stringWithUTF8String:status.c_str()];
    self.window.title = [NSString stringWithFormat:@"Momentum   /   %@     ·     %.0f u/s     ·     %@     |     %@",
                         profile, player.speed(), state, hint];
}

- (void)resetPlayer
{
    session = Session{};
    flying = false;
    waiting = practice == 2;
    jumpPressed = false;
    accumulator = 0;
    camera = locations.at(location);
    player = Player{camera.position - Vec{0,0,64}};
    if (practice == 1)
    {
        player.feet = Vec{6230,-3800,290};
        camera.yaw = 0;
        camera.pitch = 0;
    }
    if (practice == 2)
    {
        player.feet = Vec{1110,-3860,-935};
        camera.yaw = float(M_PI_2);
        camera.pitch = -.28f;
    }
    if (practice == 3)
    {
        player.feet = Vec{3300,-1980,100};
        camera.yaw = float(M_PI);
        camera.pitch = -.48f;
    }
    if (practice == 4 || practice == 5)
    {
        player.feet = practice == 4 ? Vec{-880,-3176,-185} : Vec{1592,-3880,-78};
        camera.yaw = practice == 4 ? float(M_PI) : float(M_PI_2);
        camera.pitch = 0;
    }
    player.sampleWater(collision);
    camera.position = player.eye();
    [self updateTitle];
}

- (void)toggleFlight
{
    if (flying)
    {
        Vec feet = camera.position - Vec{0,0,64};
        if (collision.sweep(feet,Vec{}).inside)
        {
            [self resetPlayer];
            return;
        }
        player = Player{feet};
    }
    else player.velocity = Vec{};
    session = Session{};
    flying = !flying;
    waiting = false;
    accumulator = 0;
    [self updateTitle];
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
    if (event.isARepeat) return;
    switch (event.keyCode)
    {
        case 53: [self setFlight:NO]; return;
        case 9: [self toggleFlight]; return;
        case 15: [self resetPlayer]; return;
        case 29:
            location = 0;
            practice = 0;
            [self resetPlayer];
            return;
        case 18:
        case 19:
            practice = event.keyCode == 18 ? 1 : 2;
            mode = practice == 1 ? Mode::Bhop : Mode::Surf;
            [self resetPlayer];
            return;
        case 20:
        case 21:
        case 23:
            practice = event.keyCode == 20 ? 3 : event.keyCode == 21 ? 4 : 5;
            [self resetPlayer];
            return;
        case 11:
            mode = mode == Mode::Bhop ? Mode::Surf : Mode::Bhop;
            accumulator = 0;
            [self updateTitle];
            return;
        case 48:
        {
            size_t step = (event.modifierFlags & NSEventModifierFlagShift) ? locations.size() - 1 : 1;
            location = (location + step) % locations.size();
            practice = 0;
            [self resetPlayer];
            return;
        }
        case 49: jumpPressed = !flying; break;
    }
    if (event.keyCode < keys.size()) keys[event.keyCode] = true;
}

- (void)keyUp:(NSEvent *)event
{
    if (event.keyCode < keys.size()) keys[event.keyCode] = false;
}

- (void)drawRect:(NSRect)rect
{
    if (!renderer) return;
    double now = CACurrentMediaTime();
    double delta = last ? std::clamp(now-last,0.,.25) : 0;
    last = now;
    float forward = float(keys[13] - keys[1]);
    float side = float(keys[2] - keys[0]);
    bool shift = NSEvent.modifierFlags & NSEventModifierFlagShift;
    if (flying)
    {
        Vec direction = camera.forward() * forward + camera.right() * side
                      + Vec{0,0,float((keys[14] || keys[49]) - keys[12])};
        float speed = shift ? 1600 : 360;
        if (simd_length(direction) > 0) camera.position += simd_normalize(direction) * speed * float(delta);
    }
    else if (!capture && self.window.isKeyWindow)
    {
        if (waiting && (side || forward || jumpPressed))
        {
            player.velocity = Vec{0,400,0};
            waiting = false;
        }
        if (!waiting) accumulator += delta;
        double step = Player::interval(mode);
        while (accumulator >= step)
        {
            Vec heading{cosf(camera.yaw),sinf(camera.yaw),0};
            Controls input{heading * forward + camera.right() * side, keys[49] || jumpPressed, keys[8], shift};
            session.tick(logic,collision,player,mode,input,camera.yaw,camera.pitch);
            jumpPressed = false;
            accumulator -= step;
        }
        camera.position = player.eye();
        if (player.feet.z < -5000) [self resetPlayer];
    }
    if (now >= nextTitle)
    {
        [self updateTitle];
        nextTitle = now + .1;
    }
    camera.underwater = collision.submerged(camera.position);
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
            auto view = [[GameView alloc] initWithFrame:bounds device:device];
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
