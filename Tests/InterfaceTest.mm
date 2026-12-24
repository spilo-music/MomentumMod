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
        NSRect bounds = NSMakeRect(0,0,1280,720);
        auto window = [[NSWindow alloc] initWithContentRect:bounds styleMask:NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
        auto hud = [[Overlay alloc] initWithFrame:bounds];
        auto dashboard = [[Dashboard alloc] initWithFrame:bounds];
        [window.contentView addSubview:hud];
        [window.contentView addSubview:dashboard];
        dashboard.hud = hud;
        dashboard.maps = @[@"TriggerTests",@"CubemapTest",@"ShaderTest"];
        dashboard.current = dashboard.map = dashboard.maps.firstObject;
        dashboard.profile = @"Bhop";
        dashboard.result = @{@"Time":@42.5,@"Splits":@[@12,@14,@16.5],@"Best":@44.75};
        __block NSString *action;
        dashboard.command = ^(NSString *key){ action=key; };
        NSString *folder = argc>1 ? @(argv[1]) : nil;
        auto click = ^(CGFloat x,CGFloat y)
        {
            auto event = [NSEvent mouseEventWithType:NSEventTypeLeftMouseDown location:NSMakePoint(x,720-y)
              modifierFlags:0 timestamp:0 windowNumber:window.windowNumber context:nil eventNumber:1 clickCount:1 pressure:1];
            [dashboard mouseDown:event];
        };
        for (NSString *page in @[@"Home",@"Maps",@"Loading",@"Settings",@"Board",@"Finish",@"Customize",@"Lobby",@"Pause"])
        {
            dashboard.playing = [page isEqual:@"Pause"];
            [dashboard show:page];
            Snapshot(dashboard,folder,page);
            if ([page isEqual:@"Home"])
            {
                click(123,303);
                assert([action isEqual:@"Maps"]);
            }
            if ([page isEqual:@"Maps"])
            {
                click(195,472);
                assert([dashboard.map isEqual:@"ShaderTest"]);
                click(716,350);
                assert([dashboard.profile isEqual:@"Surf"]);
                click(1062,611);
                assert([action isEqual:@"Start"]);
            }
        }
        [dashboard show:nil];
        hud.level = @"ShaderTest   /   Surf";
        hud.speed = 408;
        hud.detail = @"Air";
        hud.crosshair = YES;
        Snapshot(hud,folder,@"Hud");
        assert([hud componentAt:NSMakePoint(640,360)]);
        NSLog(@"Interface snapshots and menu actions passed");
    }
}
