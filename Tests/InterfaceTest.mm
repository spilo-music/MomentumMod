#import "../Source/Panorama/Runtime.hpp"
#import "../Source/Interface/Dashboard.hpp"
#import "../Source/Platform/Overlay.hpp"
#include <cassert>

void Snapshot(NSView *view, NSString *folder, NSString *name)
{
    auto image = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:image];
    auto data = [image representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    assert(data.length>1000);
    if (folder)
    {
        auto path = [folder stringByAppendingPathComponent:[name stringByAppendingString:@".png"]];
        assert([data writeToFile:path atomically:YES]);
    }
}

int main(int argc, char **argv)
{
    @autoreleasepool
    {
        [NSApplication sharedApplication];
        if ([NSBundle.mainBundle pathForResource:@"Panels" ofType:@"json"])
        {
            auto runtime = [PanelRuntime new];
            assert(runtime.layoutCount>=134);
            assert([runtime.navigation[@"settings"] count]==5);
            assert([runtime.navigation[@"replay"] count]==7);
            NSArray *top=runtime.navigation[@"top"];
            assert(top.count==3 && [top.firstObject[@"action"] isEqual:@"Maps"]);
            auto map = [runtime loading:@"TriggerTests" mode:@"Bhop" uploading:NO];
            assert([map[@"MapName"][@"text"] isEqual:@"TriggerTests"]);
            assert(map[@"BonusesCount"] && !map[@"BonusCount"]);
            assert([map[@"MapName"][@"x"] doubleValue]==48);
            assert([map[@"ProgressBar"][@"y"] doubleValue]==1060);
            assert([map[@"GameModeTip"][@"h"] doubleValue]>0);
            auto next = [runtime loading:@"ShaderTest" mode:@"Surf" uploading:YES];
            assert([next[@"MapName"][@"text"] isEqual:@"ShaderTest"]);
            assert(!next[@"BonusesCount"] && [next[@"PercentText"][@"text"] isEqual:@"2 / 2"]);
            NSLog(@"Panorama XML, style and event tests passed");
        }
        NSRect bounds = NSMakeRect(0,0,1280,720);
        auto window = [[NSWindow alloc] initWithContentRect:bounds styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        auto hud = [[Overlay alloc] initWithFrame:bounds];
        auto dashboard = [[Dashboard alloc] initWithFrame:bounds];
        [window.contentView addSubview:hud];
        [window.contentView addSubview:dashboard];
        dashboard.hud = hud;
        assert([[hud actionAt:.5] isEqual:@"PlayPause"]);
        assert(![hud actionAt:.1]);
        dashboard.maps = @[@"TriggerTests",@"CubemapTest",@"ShaderTest"];
        dashboard.current = dashboard.map = dashboard.maps.firstObject;
        dashboard.profile = @"Bhop";
        dashboard.result = @{@"Time":@42.5,@"Splits":@[@12,@14,@16.5],@"Best":@44.75,@"Previous":@[@13,@13.5,@18.25]};
        __block NSString *action;
        dashboard.command = ^(NSString *key){ action=key; };
        NSString *folder = argc>1 ? @(argv[1]) : nil;
        auto click = ^(CGFloat x,CGFloat y)
        {
            auto event = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSMakePoint(x,720-y)
              modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1];
            [dashboard mouseDown:event];
        };
        for (NSString *page in @[@"Home",@"Maps",@"Loading",@"Settings",@"Board",@"Finish",@"Customize",@"Lobby",@"Pause",@"Learn",@"Profile",@"Gallery",@"QuitPrompt"])
        {
            dashboard.playing = [page isEqual:@"Pause"];
            [dashboard show:page];
            Snapshot(dashboard,folder,page);
            if ([page isEqual:@"Learn"])
            {
                click(1044,325);
                assert([action isEqual:@"Lesson2"]);
            }
            if ([page isEqual:@"Finish"])
            {
                click(971,310);
                Snapshot(dashboard,folder,@"Details");
            }
            if ([page isEqual:@"Settings"])
            {
                click(180,293);
                Snapshot(dashboard,folder,@"Video");
                click(180,hud.replayCommands.count ? 404 : 346);
                Snapshot(dashboard,nil,@"Interface");
                click(475,248);
                assert([dashboard.page isEqual:@"Customize"]);
                Snapshot(dashboard,nil,@"Customize");
                click(105,60);
                assert([dashboard.page isEqual:@"Settings"]);
            }
            if ([page isEqual:@"Home"])
            {
                click(252,25);
                assert([action isEqual:@"Maps"]);
                click(1260,92);
                assert([dashboard.page isEqual:@"Lobby"]);
                Snapshot(dashboard,nil,@"Lobby");
                click(765,84);
                assert([dashboard.page isEqual:@"Home"]);
            }
            if ([page isEqual:@"Maps"])
            {
                click(195,510);
                assert([dashboard.map isEqual:@"ShaderTest"]);
                click(470,110);
                assert([dashboard.profile isEqual:@"Surf"]);
                click(1062,634);
                assert([action isEqual:@"Start"]);
                click(1137,253);
                assert([dashboard.page isEqual:@"Gallery"]);
                Snapshot(dashboard,nil,@"Gallery");
                click(1010,570);
                assert([dashboard.page isEqual:@"Maps"]);
            }
        }
        dashboard.maps = [dashboard.maps arrayByAddingObject:@"BhopMomTrainingBeta"];
        [dashboard show:@"Maps"];
        Snapshot(dashboard,nil,@"Maps");
        click(475,630);
        Snapshot(dashboard,nil,@"Maps");
        click(195,300);
        assert([dashboard.map isEqual:@"BhopMomTrainingBeta"] && [dashboard.profile isEqual:@"Bhop"]);
        click(360,630);
        Snapshot(dashboard,nil,@"Maps");
        click(195,300);
        assert([dashboard.map isEqual:@"TriggerTests"]);
        [dashboard show:nil];
        hud.level = @"ShaderTest   /   Surf";
        hud.speed = 408;
        hud.detail = @"Air";
        hud.crosshair = YES;
        Snapshot(hud,folder,@"Hud");
        assert([hud componentAt:NSMakePoint(640,360)]);
        hud.crosshair = NO;
        hud.replayFraction = .45;
        hud.replayText = @"Tick 450 / 1000";
        Snapshot(hud,folder,@"Replay");
        NSLog(@"Interface snapshots and menu actions passed");
    }
}
