#import "MapLibrary.hpp"
#import "../Interface/Bindings.hpp"
#include "../Graphics/Renderer.hpp"
#include "../Gameplay/Practice.hpp"
#import "Overlay.hpp"
#import "../Interface/Dashboard.hpp"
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
    Overlay *hud;
    Dashboard *menuView;
    NSMutableArray<NSNumber *> *splits;
    double splitTime;
    BOOL hideHud;
    float sensitivity, vertical;
    NSArray<NSString *> *maps;
    NSString *level, *feedback;
    double feedbackUntil;
    Replay replay;
    BOOL assisted;
    NSMutableArray<NSString *> *points;
    NSInteger selected;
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

- (NSString *)pointKey
{
    return [@"LocationsV1." stringByAppendingString:level];
}

- (NSString *)bestKey
{
    return [NSString stringWithFormat:@"Best.%@.%d.%d",level,int(mode),session.track];
}

- (void)notify:(NSString *)message
{
    feedback = message;
    feedbackUntil = CACurrentMediaTime()+2;
}

- (void)loadLevel:(NSString *)name
{
    auto path = MapResource(name,@"bsp");
    if (!path) throw std::runtime_error("Map missing");
    auto world = LoadWorld(path.fileSystemRepresentation);
    [self install:name world:world];
}

- (void)install:(NSString *)name world:(World &)world
{
    auto next = std::make_unique<Renderer>(self.device, world);
    std::vector<Camera> starts;
    auto addLocation = [&](Destination point)
    {
        starts.push_back({point.position,point.yaw * float(M_PI / 180),0});
    };
    addLocation(world.spawn);
    for (auto point : world.destinations)
        if (simd_distance(point.position,world.spawn.position) > 32) addLocation(point);
    level = name;
    locations = std::move(starts);
    renderer = std::move(next);
    collision = std::move(world.collision);
    logic = std::move(world.logic);
    location = 0;
    practice = 0;
    last = feedbackUntil = 0;
    points = [[NSUserDefaults.standardUserDefaults stringArrayForKey:self.pointKey] mutableCopy] ?: [NSMutableArray array];
    selected = NSInteger(points.count)-1;
    keys.fill(false);
    [self resetPlayer];
}

- (void)syncMenu
{
    menuView.current = menuView.map = level;
    menuView.profile = mode == Mode::Surf ? @"Surf" : @"Bhop";
    menuView.track = session.track;
}

- (void)openPage:(NSString *)page
{
    [self setFlight:NO];
    [self syncMenu];
    [menuView show:page];
}

- (void)resume
{
    menuView.playing = YES;
    menuView.current = level;
    [menuView show:nil];
    last = 0;
    [self.window makeFirstResponder:self];
    [self setFlight:!replay.active];
}

- (void)startMap:(NSString *)name
{
    [self startMap:name lesson:0];
}

- (void)startMap:(NSString *)name lesson:(int)lesson
{
    if ([menuView.page isEqual:@"Loading"]) return;
    [self setFlight:NO];
    menuView.map = name;
    menuView.uploading = NO;
    [menuView show:@"Loading"];
    NSString *path = MapResource(name,@"bsp");
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
        try
        {
            if (!path) throw std::runtime_error("Map missing");
            auto world = std::make_shared<World>(LoadWorld(path.fileSystemRepresentation));
            dispatch_async(dispatch_get_main_queue(),^{
                try
                {
                    self->menuView.uploading = YES;
                    [self->menuView display];
                    [self install:name world:*world];
                    self->mode = [self->menuView.profile isEqual:@"Surf"] ? Mode::Surf : Mode::Bhop;
                    if (lesson)
                    {
                        self->practice = lesson;
                        [self resetPlayer];
                    }
                    auto prefs = NSUserDefaults.standardUserDefaults;
                    NSString *key = [@"Count." stringByAppendingString:name];
                    [prefs setInteger:[prefs integerForKey:key]+1 forKey:key];
                    [prefs setDouble:NSDate.date.timeIntervalSince1970 forKey:[@"Played." stringByAppendingString:name]];
                    [self resume];
                }
                catch (const std::exception &error)
                {
                    [self->menuView show:@"Maps"];
                    self->menuView.notice = @(error.what());
                }
            });
        }
        catch (const std::exception &error)
        {
            NSString *reason = @(error.what());
            dispatch_async(dispatch_get_main_queue(),^{
                [self->menuView show:@"Maps"];
                self->menuView.notice = reason;
            });
        }
    });
}

- (void)applySettings
{
    auto preferences = NSUserDefaults.standardUserDefaults;
    self.preferredFramesPerSecond = [preferences integerForKey:@"Rate"];
    sensitivity = .000024f*[preferences floatForKey:@"Sensitivity"];
    vertical = [preferences boolForKey:@"Invert"] ? -sensitivity : sensitivity;
}

- (void)command:(NSString *)key
{
    if ([key hasPrefix:@"Lesson"])
    {
        int lesson = [key substringFromIndex:6].intValue;
        menuView.profile = lesson==2 ? @"Surf" : @"Bhop";
        return [self startMap:@"TriggerTests" lesson:lesson];
    }
    if ([key isEqual:@"Apply"]) [self applySettings];
    else if ([key isEqual:@"Fullscreen"]) [self.window toggleFullScreen:nil];
    else if ([key isEqual:@"Maps"]) [self openPage:@"Maps"];
    else if ([key isEqual:@"Start"]) [self startMap:menuView.map];
    else if ([key isEqual:@"Resume"]) [self resume];
    else if ([key isEqual:@"Quit"]) [NSApp terminate:nil];
    else if ([key isEqual:@"Home"])
    {
        menuView.playing = NO;
        [self resetPlayer];
        [self openPage:@"Home"];
    }
    else if ([key isEqual:@"Retry"]) { [self resetPlayer]; [self resume]; }
    else if ([key isEqual:@"Replay"] && replay.begin()) [self resume];
}

- (void)chooseMap:(NSMenuItem *)item
{
    if ([menuView.page isEqual:@"Loading"]) return;
    [self syncMenu];
    if ([item.title hasPrefix:@"Surf"]) menuView.profile = @"Surf";
    if ([item.title hasPrefix:@"Bhop"]) menuView.profile = @"Bhop";
    [self startMap:item.title];
}

- (void)finishRun
{
    auto prefs = NSUserDefaults.standardUserDefaults;
    double best = [prefs doubleForKey:self.bestKey];
    [splits addObject:@(session.elapsed-splitTime)];
    NSString *key = [NSString stringWithFormat:@"Runs.%@.%d.%d",level,int(mode),session.track];
    NSMutableArray *runs = [[prefs arrayForKey:key] mutableCopy] ?: [NSMutableArray array];
    NSDictionary *first = runs.firstObject;
    NSArray *previous = best>0 && [first[@"Time"] doubleValue]==best ? first[@"Splits"] : nil;
    NSDictionary *entry = @{@"Time":@(session.elapsed),@"Best":@(best),@"Practice":@(assisted),@"Splits":[splits copy]};
    if (!assisted)
    {
        if (!best || session.elapsed < best) [prefs setDouble:session.elapsed forKey:self.bestKey];
        [runs addObject:entry];
        [runs sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"Time" ascending:YES]]];
        if (runs.count>100) [runs removeLastObject];
        [prefs setObject:runs forKey:key];
    }
    NSMutableDictionary *summary = [entry mutableCopy];
    if (previous) summary[@"Previous"] = previous;
    menuView.result = summary;
    [self openPage:@"Finish"];
}

- (void)selectPoint:(NSInteger)index
{
    if (!points.count) return [self notify:@"Save a location first with K"];
    selected = (index+NSInteger(points.count)) % NSInteger(points.count);
    PracticePoint point;
    if (!point.decode(points[selected].UTF8String,collision,logic))
        return [self notify:@"Location unavailable on this map"];
    splits = [NSMutableArray array];
    splitTime = 0;
    session = Session{};
    session.track = point.track;
    session.stage = point.stage;
    session.progress = point.progress;
    session.name = point.name;
    session.elapsed = point.elapsed;
    splitTime = session.elapsed;
    session.running = point.running;
    mode = point.mode;
    player = point.player;
    camera = {player.eye(),point.yaw,point.pitch};
    replay = Replay{};
    assisted = YES;
    accumulator = 0;
    waiting = flying = jumpPressed = false;
    [self notify:[NSString stringWithFormat:@"Practice   ·   Location %ld of %lu",selected+1,points.count]];
}

- (void)savePoint
{
    if (waiting || flying || replay.active || collision.sweep(player.feet,Vec{},player.height()).inside)
        return [self notify:@"Return to normal movement before saving"];
    PracticePoint point{player,camera.yaw,camera.pitch,mode,session.track,session.stage,
                        session.progress,session.elapsed,session.running,session.name};
    [points addObject:[NSString stringWithUTF8String:point.encode().c_str()]];
    selected = NSInteger(points.count)-1;
    [NSUserDefaults.standardUserDefaults setObject:points forKey:self.pointKey];
    [self notify:[NSString stringWithFormat:@"Saved location %ld   ·   L to return",selected+1]];
}

- (void)practiceAction:(NSMenuItem *)sender
{
    if (!menuView.hidden) return;
    switch (sender.tag)
    {
        case 0: [self savePoint]; break;
        case 1: [self selectPoint:selected]; break;
        case 2: [self selectPoint:selected-1]; break;
        case 3: [self selectPoint:selected+1]; break;
        case 4: [self selectPoint:0]; break;
        case 5: [self selectPoint:NSInteger(points.count)-1]; break;
        case 6:
        case 7:
        {
            if (!points.count) return [self notify:@"No saved locations"];
            [self setFlight:NO];
            auto alert = [NSAlert new];
            alert.messageText = sender.tag == 6 ? @"Remove the selected location?" : @"Remove all saved locations for this map?";
            [alert addButtonWithTitle:@"Cancel"];
            [alert addButtonWithTitle:@"Remove"];
            if ([alert runModal] != NSAlertSecondButtonReturn) return;
            if (sender.tag == 6) [points removeObjectAtIndex:selected];
            else [points removeAllObjects];
            selected = std::min(selected,NSInteger(points.count)-1);
            [NSUserDefaults.standardUserDefaults setObject:points forKey:self.pointKey];
            [self notify:@"Locations updated"];
            break;
        }
    }
}

- (void)prepare
{
    capture = NSProcessInfo.processInfo.environment[@"MomentumCapture"];
    auto available = [NSMutableArray array];
    auto mapMenu = [NSMenu new];
    auto mapItem = [NSApp.mainMenu addItemWithTitle:@"Maps" action:nil keyEquivalent:@""];
    mapMenu.title = @"Maps";
    mapItem.submenu = mapMenu;
    for (NSString *name in InstalledMaps())
    {
        if (!MapResource(name,@"bsp")) continue;
        [available addObject:name];
        auto choice = [mapMenu addItemWithTitle:name action:@selector(chooseMap:) keyEquivalent:@""];
        choice.target = self;
    }
    maps = available;
    auto practiceMenu = [[NSMenu alloc] initWithTitle:@"Practice"];
    auto practiceItem = [NSApp.mainMenu addItemWithTitle:@"Practice" action:nil keyEquivalent:@""];
    practiceItem.submenu = practiceMenu;
    NSInteger tag = 0;
    for (NSString *label in @[@"Save Location   (K)",@"Load Location   (L)",@"Previous   ([)",@"Next   (])",
                             @"First Location",@"Last Location",@"Remove Selected…",@"Remove All on Map…"])
    {
        auto action = [practiceMenu addItemWithTitle:label action:@selector(practiceAction:) keyEquivalent:@""];
        action.target = self;
        action.tag = tag++;
    }
    hud = [[Overlay alloc] initWithFrame:self.bounds];
    hud.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    hud.wantsLayer = YES;
    [self addSubview:hud];
    NSString *initial = capture ? NSProcessInfo.processInfo.environment[@"MomentumMap"] : nil;
    [self loadLevel:initial ?: @"TriggerTests"];
    self.depthStencilPixelFormat = MTLPixelFormatDepth32Float;
    self.clearColor = MTLClearColorMake(.54, .69, .79, 1);
    menuView = [[Dashboard alloc] initWithFrame:self.bounds];
    menuView.maps = maps;
    menuView.hud = hud;
    menuView.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    menuView.wantsLayer = YES;
    __weak GameView *weak = self;
    menuView.command = ^(NSString *action){ [weak command:action]; };
    [self addSubview:menuView];
    [self applySettings];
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
    if (capture) [menuView show:nil];
    else [self openPage:@"Home"];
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
    auto status = session.status();
    NSString *clock = session.running || session.armed || session.finished ? @(status.c_str()) : @"";
    NSString *message = clock.length ? @"" : @(status.c_str());
    double best = [NSUserDefaults.standardUserDefaults doubleForKey:self.bestKey];
    if (best > 0 && clock.length) clock = [clock stringByAppendingFormat:@"   PB %.3f", best];
    if (replay.active)
    {
        state = replay.paused ? @"Paused" : @"Replay";
        clock = [NSString stringWithFormat:@"Replay    %.1f / %.1f s",replay.position(),replay.duration()];
        message = @"Space   Pause     ← / →   Seek     [ / ]   Step     P   Return";
        hud.replayText = [NSString stringWithFormat:@"Tick   %zu / %zu      •      %.2f / %.2f s",replay.tick(),replay.length(),replay.position(),replay.duration()];
        hud.replayPaused = replay.paused;
    }
    hud.level = [NSString stringWithFormat:@"%@   /   %@%@",level,profile,assisted ? @"  ·  Practice" : @""];
    Vec eye = replay.active ? replay.current().eye : camera.position;
    hud.coordinates = [NSString stringWithFormat:@"X %.1f    Y %.1f    Z %.1f",eye.x,eye.y,eye.z];
    hud.detail = state;
    hud.replayFraction = replay.active && replay.duration()>0 ? replay.position()/replay.duration() : -1;
    hud.clockText = clock;
    hud.message = CACurrentMediaTime() < feedbackUntil ? feedback : message;
    hud.speed = lroundf(replay.active ? replay.current().speed : player.speed());
    hud.pressed = keys[0] | keys[13]<<1 | keys[1]<<2 | keys[2]<<3 | keys[8]<<4 | keys[49]<<5;
    hud.crosshair = !replay.active;
    hud.help = captured || replay.active ? @"" : @"Click to look     M   Maps     K / L   Save / Load     P   Replay     H   HUD     R   Retry";
    hud.needsDisplay = YES;
    NSString *title = [NSString stringWithFormat:@"Momentum   /   %@   ·   %@",level,profile];
    if (![title isEqual:self.window.title]) self.window.title = title;
}

- (void)resetPlayer
{
    splits = [NSMutableArray array];
    splitTime = 0;
    session = Session{};
    assisted = practice != 0 || location != 0;
    replay = Replay{};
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
    splits = [NSMutableArray array];
    splitTime = 0;
    session = Session{};
    assisted = YES;
    replay = Replay{};
    flying = !flying;
    waiting = false;
    accumulator = 0;
    [self updateTitle];
}

- (void)windowDidResignKey:(NSNotification *)note { [self setFlight:NO]; }
- (void)windowWillClose:(NSNotification *)note { [self setFlight:NO]; [NSApp terminate:nil]; }
- (void)replayInput:(NSEvent *)event
{
    auto p = [self convertPoint:event.locationInWindow fromView:nil];
    CGFloat y = self.isFlipped ? self.bounds.size.height-p.y : p.y;
    CGFloat x = p.x/self.bounds.size.width;
    if (y>=32 && y<=53)
    {
        double fraction=std::clamp((x-.12)/.76,0.,1.);
        replay.seek(fraction*replay.duration()-replay.position());
    }
    else if (event.type==NSEventTypeLeftMouseDown && y<32)
    {
        NSString *action=[hud actionAt:x];
        if ([action isEqual:@"GoToStart"]) replay.goToTick(1);
        if ([action isEqual:@"GoToPreviousTick"]) replay.step(-1);
        if ([action isEqual:@"GoToNextTick"]) replay.step(1);
        if ([action isEqual:@"GoToPreviousChapter"]) replay.chapter(-1);
        if ([action isEqual:@"GoToNextChapter"]) replay.chapter(1);
        if ([action isEqual:@"PlayPause"]) [self togglePlayback];
        if ([action isEqual:@"SelectTick"])
        {
            replay.paused = true;
            auto prompt = [NSAlert new];
            prompt.messageText = [NSString stringWithFormat:@"Go to tick (1–%zu)",replay.length()];
            NSTextField *field = [NSTextField textFieldWithString:@(replay.tick()).stringValue];
            field.frame = NSMakeRect(0,0,240,26);
            prompt.accessoryView = field;
            prompt.window.initialFirstResponder = field;
            [prompt addButtonWithTitle:@"Go"];
            [prompt addButtonWithTitle:@"Cancel"];
            if ([prompt runModal]==NSAlertFirstButtonReturn) replay.goToTick(field.integerValue);
        }
    }
}

- (void)togglePlayback
{
    if (replay.paused && replay.position() >= replay.duration()) replay.seek(-replay.duration());
    replay.paused = !replay.paused;
}

- (void)mouseDown:(NSEvent *)event
{
    if (!menuView.hidden) return;
    if (replay.active) return [self replayInput:event];
    [self.window makeFirstResponder:self];
    [self setFlight:YES];
}

- (void)mouseDragged:(NSEvent *)event
{
    if (replay.active) return [self replayInput:event];
    [self mouseMoved:event];
}

- (void)mouseMoved:(NSEvent *)event
{
    if (!captured || replay.active) return;
    camera.yaw -= float(event.deltaX) * sensitivity;
    camera.pitch = std::clamp(camera.pitch - float(event.deltaY) * vertical, -1.565f, 1.565f);
}

- (void)keyDown:(NSEvent *)event
{
    if (!menuView.hidden) return [menuView handle:event];
    if (event.isARepeat) return;
    if (event.keyCode == 46) return [self openPage:@"Maps"];
    if (event.keyCode == 48 && !(event.modifierFlags & NSEventModifierFlagShift)) return [self openPage:@"Board"];
    if (event.keyCode == 4) { hideHud = !hideHud; return; }
    if (event.keyCode == 35)
    {
        keys.fill(false);
        jumpPressed = false;
        if (replay.active) { replay.active = false; [self setFlight:YES]; }
        else if (flying || !replay.begin()) [self notify:@"Move before starting a replay"];
        else [self setFlight:NO];
        return;
    }
    if (replay.active)
    {
        if (event.keyCode == 53) { replay.active = false; [self setFlight:NO]; }
        if (event.keyCode == 49) [self togglePlayback];
        if (event.keyCode == 33 || event.keyCode == 30) replay.step(event.keyCode==33 ? -1 : 1);
        if (event.keyCode == 123 || event.keyCode == 124) replay.seek(event.keyCode == 123 ? -5 : 5);
        return;
    }
    if ((event.keyCode == 18 || event.keyCode == 19 || event.keyCode == 20 ||
         event.keyCode == 21 || event.keyCode == 23) && ![level isEqual:@"TriggerTests"])
        return [self notify:@"Practice shortcuts 1–5 are on TriggerTests"];
    NSUInteger code = MovementCode(event.keyCode);
    switch (code)
    {
        case 40: [self savePoint]; return;
        case 37: [self selectPoint:selected]; return;
        case 33: [self selectPoint:selected-1]; return;
        case 30: [self selectPoint:selected+1]; return;
        case 53: [self openPage:@"Pause"]; return;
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
            if (session.running) assisted = YES;
            mode = mode == Mode::Bhop ? Mode::Surf : Mode::Bhop;
            accumulator = 0;
            [self updateTitle];
            return;
        case 45:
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
    if (code < keys.size()) keys[code] = true;
}

- (void)keyUp:(NSEvent *)event
{
    NSUInteger code = MovementCode(event.keyCode);
    if (code < keys.size()) keys[code] = false;
}

- (void)drawRect:(NSRect)rect
{
    if (!renderer) return;
    double now = CACurrentMediaTime();
    double delta = last ? std::clamp(now-last,0.,.25) : 0;
    last = now;
    hud.editing = [menuView.page isEqual:@"Customize"];
    hud.hidden = !hud.editing && (!menuView.hidden || hideHud);
    if (!menuView.hidden)
    {
        [menuView refresh];
        if (hud.editing) [self updateTitle];
        renderer->draw(self,camera,nil);
        return;
    }
    float forward = float(keys[13] - keys[1]);
    float side = float(keys[2] - keys[0]);
    bool shift = NSEvent.modifierFlags & NSEventModifierFlagShift;
    if (replay.active)
    {
        if (!replay.paused && self.window.isKeyWindow) replay.seek(delta);
    }
    else if (flying)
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
            bool wasFinished = session.finished;
            int stage = session.stage;
            session.tick(logic,collision,player,mode,input,camera.yaw,camera.pitch);
            replay.record(player,camera.yaw,camera.pitch,step,session.stage!=stage || session.finished!=wasFinished);
            if (session.armed)
            {
                [splits removeAllObjects];
                splitTime = 0;
            }
            if (session.running && session.stage > stage && stage > 0)
            {
                [splits addObject:@(session.elapsed-splitTime)];
                splitTime = session.elapsed;
            }
            if (session.finished && !wasFinished && session.elapsed > 0)
            {
                accumulator = 0;
                [self finishRun];
                break;
            }
            jumpPressed = false;
            accumulator -= step;
        }
        camera.position = player.eye();
        if (player.feet.z < ([level isEqual:@"TriggerTests"] ? -5000 : -33000)) [self resetPlayer];
    }
    if (now >= nextTitle)
    {
        [self updateTitle];
        nextTitle = now + 1./30;
    }
    Camera view = camera;
    if (replay.active)
    {
        const auto &frame = replay.current();
        view = {frame.eye,frame.yaw,frame.pitch};
    }
    view.underwater = collision.submerged(view.position);
    renderer->draw(self, view, capture);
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
