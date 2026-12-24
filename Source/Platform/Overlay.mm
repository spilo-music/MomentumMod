#import "../Interface/Bindings.hpp"
#import "Overlay.hpp"

@implementation Overlay
{
    NSMutableDictionary<NSString *,NSValue *> *regions;
}
- (NSView *)hitTest:(NSPoint)point { return nil; }

- (NSString *)componentAt:(NSPoint)point
{
    NSPoint p = [self convertPoint:point fromView:nil];
    for (NSString *key in regions) if (NSPointInRect(p,regions[key].rectValue)) return key;
    return nil;
}

- (void)move:(NSString *)key to:(NSPoint)point
{
    auto p = [self convertPoint:point fromView:nil];
    if (fabs(p.x-self.bounds.size.width/2)<7) p.x=self.bounds.size.width/2;
    if (fabs(p.y-self.bounds.size.height/2)<7) p.y=self.bounds.size.height/2;
    [NSUserDefaults.standardUserDefaults setObject:@[@(p.x/self.bounds.size.width),@(p.y/self.bounds.size.height)]
                                           forKey:[@"Position." stringByAppendingString:key]];
    self.needsDisplay = YES;
}

- (void)cycleLayout
{
    auto defaults = NSUserDefaults.standardUserDefaults;
    NSInteger index = [defaults integerForKey:@"Layout"];
    NSArray *keys = @[@"HudSize",@"HudSpeed",@"HudTimer",@"HudDot",@"HudKeys",@"Color",@"Font",
                      @"HudPosition",@"Position.Position",@"Position.Speed",@"Position.Timer",@"Position.Dot",@"Position.Keys"];
    NSMutableDictionary *snapshot = [NSMutableDictionary dictionary];
    for (NSString *key in keys) snapshot[key] = [defaults objectForKey:key];
    [defaults setObject:snapshot forKey:[NSString stringWithFormat:@"Layout.%ld",long(index)]];
    index = (index+1)%3;
    NSDictionary *next = [defaults dictionaryForKey:[NSString stringWithFormat:@"Layout.%ld",long(index)]];
    [self resetLayout];
    for (NSString *key in keys) if (next[key]) [defaults setObject:next[key] forKey:key];
    [defaults setInteger:index forKey:@"Layout"];
    self.needsDisplay = YES;
}

- (void)resetLayout
{
    for (NSString *key in @[@"Speed",@"Timer",@"Keys",@"Dot",@"Position",@"Size",@"Color",@"Font"])
    {
        auto prefs = NSUserDefaults.standardUserDefaults;
        [prefs removeObjectForKey:[@"Position." stringByAppendingString:key]];
        [prefs removeObjectForKey:[@"Hud" stringByAppendingString:key]];
        if ([key isEqual:@"Color"] || [key isEqual:@"Font"]) [prefs removeObjectForKey:key];
    }
}

- (NSArray<NSString *> *)commands
{
    return self.replayCommands.count ? self.replayCommands : @[@"GoToPreviousTick",@"PlayPause",@"GoToNextTick"];
}

- (NSString *)actionAt:(CGFloat)fraction
{
    NSArray *actions = self.commands;
    NSInteger index = floor((fraction-.2)*actions.count/.6);
    return index>=0 && index<NSInteger(actions.count) ? actions[index] : nil;
}

- (void)drawRect:(NSRect)rect
{
    auto prefs = NSUserDefaults.standardUserDefaults;
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    CGFloat scale = [prefs doubleForKey:@"HudSize"]*.01*MIN(1.,width/900.);
    auto dark = [NSColor colorWithWhite:.035 alpha:.74];
    auto white = NSColor.whiteColor;
    NSArray *colors = @[[NSColor colorWithSRGBRed:.44 green:.94 blue:1 alpha:1],white,
                        NSColor.systemOrangeColor,NSColor.systemCyanColor];
    NSColor *accent = colors[[prefs integerForKey:@"Color"]%4];
    regions = [NSMutableDictionary dictionary];
    auto box = ^(NSString *key,CGFloat x,CGFloat y,CGFloat w,CGFloat h)
    {
        NSArray *saved = [prefs arrayForKey:[@"Position." stringByAppendingString:key]];
        if (saved.count==2) { x=[saved[0] doubleValue]*width; y=[saved[1] doubleValue]*height; }
        w*=scale;
        h*=scale;
        NSRect area = NSMakeRect(MAX(0,MIN(width-w,x-w/2)),MAX(0,MIN(height-h,y-h/2)),w,h);
        regions[key]=[NSValue valueWithRect:area];
        if (self.editing)
        {
            [dark setFill];
            NSRectFill(area);
            [accent setStroke];
            [NSBezierPath strokeRect:area];
        }
        return area;
    };
    auto label = ^(NSString *text,CGFloat x,CGFloat y,CGFloat size,NSColor *color)
    {
        if (!text.length) return;
        auto font = [prefs boolForKey:@"Font"] ? [NSFont monospacedSystemFontOfSize:size*scale weight:NSFontWeightBold] :
             [NSFont monospacedDigitSystemFontOfSize:size*scale weight:NSFontWeightBold];
        NSDictionary *attrs = @{NSFontAttributeName:font,NSForegroundColorAttributeName:color};
        auto span = [text sizeWithAttributes:attrs];
        NSPoint p = NSMakePoint(x-span.width/2,y-span.height/2);
        [text drawAtPoint:NSMakePoint(p.x+1,p.y-2) withAttributes:@{NSFontAttributeName:font,NSForegroundColorAttributeName:dark}];
        [text drawAtPoint:p withAttributes:attrs];
    };
    if (self.editing)
    {
        [[NSColor colorWithRed:1 green:.68 blue:.06 alpha:.7] setFill];
        NSRectFill(NSMakeRect(width/2,0,1,height));
        NSRectFill(NSMakeRect(0,height/2,width,1));
    }
    if (!self.crosshair && self.replayFraction>=0)
    {
        [dark setFill];
        NSRectFill(NSMakeRect(0,0,width,86));
        label(self.replayText,width*.5,64,15,white);
        NSDictionary *icons = @{@"GoToStart":@"|◀",@"GoToPreviousChapter":@"◀◀",@"GoToPreviousTick":@"◀",
                                  @"PlayPause":self.replayPaused ? @"▶" : @"Ⅱ",@"GoToNextTick":@"▶",
                                  @"GoToNextChapter":@"▶▶",@"SelectTick":@"Tick…"};
        NSArray *actions = self.commands;
        for (NSUInteger i=0;i<actions.count;i++)
        {
            CGFloat center = width*(.2+.6*(i+.5)/actions.count);
            label(icons[actions[i]],center,17,15,[actions[i] isEqual:@"PlayPause"] ? accent : white);
        }
        [NSColor.grayColor setFill];
        NSRectFill(NSMakeRect(width*.12,38,width*.76,5));
        [accent setFill];
        NSRectFill(NSMakeRect(width*.12,38,width*.76*self.replayFraction,5));
    }
    if ([prefs boolForKey:@"HudTimer"])
    {
        auto r = box(@"Timer",width/2,height-52*scale,460,68);
        label(self.clockText.length ? self.clockText : @"00:00.000",NSMidX(r),NSMidY(r)+10*scale,20,white);
        label(self.level,NSMidX(r),NSMidY(r)-16*scale,13,accent);
    }
    if ([prefs boolForKey:@"HudSpeed"])
    {
        auto r = box(@"Speed",width/2,height*.245,200,82);
        label(@(self.speed).stringValue,NSMidX(r),NSMidY(r)+9*scale,40,accent);
        label([@"u/s    ·    " stringByAppendingString:self.detail ?: @""],NSMidX(r),NSMidY(r)-24*scale,13,white);
    }
    if ([prefs boolForKey:@"HudPosition"])
    {
        auto r = box(@"Position",width*.81,height*.78,310,38);
        label(self.coordinates,NSMidX(r),NSMidY(r),14,white);
    }
    if (self.crosshair && [prefs boolForKey:@"HudKeys"])
    {
        auto r = box(@"Keys",width*.5,66*scale,208,34);
        NSArray *bindings = AssignedKeys();
        NSInteger order[] = {1,0,2,3,5,4};
        for (NSInteger i=0;i<6;++i)
        {
            BOOL on = self.pressed & (1UL<<i);
            NSRect cell = NSMakeRect(r.origin.x+(4+i*29)*scale,r.origin.y+4*scale,(i==5?54:26)*scale,26*scale);
            [(on ? accent : dark) setFill];
            [[NSBezierPath bezierPathWithRoundedRect:cell xRadius:3 yRadius:3] fill];
            NSString *title = KeyTitle(bindings[order[i]]);
            label([title isEqual:@"Space"] && i!=5 ? @"␣" : title,NSMidX(cell),NSMidY(cell),12,on ? NSColor.blackColor : white);
        }
    }
    if (self.crosshair && [prefs boolForKey:@"HudDot"])
    {
        [accent setFill];
        [[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(box(@"Dot",width/2,height/2,28,28),11*scale,11*scale)] fill];
    }
    label(self.message,width/2,height*.78,16,white);
    if (self.crosshair) label(self.help,width/2,18,12,white);
}
@end
