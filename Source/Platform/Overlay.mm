#import "Overlay.hpp"

@implementation Overlay
- (NSView *)hitTest:(NSPoint)point { return nil; }

- (void)drawRect:(NSRect)rect
{
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    NSColor *white = NSColor.whiteColor;
    NSColor *mint = [NSColor colorWithRed:.45 green:.98 blue:.84 alpha:1];
    NSColor *dark = [NSColor colorWithRed:.045 green:.075 blue:.095 alpha:.85];
    auto panel = ^(NSRect area, NSColor *color)
    {
        [color setFill];
        [[NSBezierPath bezierPathWithRoundedRect:area xRadius:6 yRadius:6] fill];
    };
    auto label = ^(NSString *text, NSRect area, CGFloat size, NSColor *color, NSTextAlignment alignment)
    {
        if (!text.length) return;
        auto style = [NSMutableParagraphStyle new];
        style.alignment = alignment;
        style.lineBreakMode = NSLineBreakByTruncatingTail;
        auto font = [NSFont monospacedDigitSystemFontOfSize:size weight:NSFontWeightSemibold];
        NSDictionary *attrs = @{NSFontAttributeName:font,NSForegroundColorAttributeName:color,
                                 NSParagraphStyleAttributeName:style};
        area.origin.y += floor((area.size.height-[text sizeWithAttributes:attrs].height)*.5);
        [text drawInRect:area withAttributes:attrs];
    };
    panel(NSMakeRect(18,height-58,224,40),dark);
    label(self.level,NSMakeRect(30,height-58,200,40),14,white,NSTextAlignmentLeft);
    if (self.clockText.length)
    {
        CGFloat span = MIN(360,width-280);
        panel(NSMakeRect(width-span-18,height-58,span,40),dark);
        label(self.clockText,NSMakeRect(width-span-8,height-58,span-20,40),15,mint,NSTextAlignmentCenter);
    }
    if (self.message.length)
    {
        panel(NSMakeRect(width/2-193,height-106,386,34),dark);
        label(self.message,NSMakeRect(width/2-182,height-106,364,34),14,white,NSTextAlignmentCenter);
    }
    if (self.crosshair)
    {
        auto dot = NSMakeRect(floor(width/2)-2,floor(height/2)-2,4,4);
        panel(NSInsetRect(dot,-1,-1),dark);
        panel(dot,white);
    }
    CGFloat base = self.help.length ? 58 : 20;
    panel(NSMakeRect(width/2-101,base,202,58),dark);
    label([NSString stringWithFormat:@"%ld",(long)self.speed],NSMakeRect(width/2-94,base,84,58),30,mint,NSTextAlignmentRight);
    label(@"u/s",NSMakeRect(width/2,base+27,96,23),12,white,NSTextAlignmentLeft);
    label(self.detail,NSMakeRect(width/2,base+7,96,23),12,white,NSTextAlignmentLeft);
    NSArray *keys = @[@"A",@"W",@"S",@"D",@"C",@"Space"];
    CGFloat x = 18;
    for (NSUInteger i = 0; i < keys.count; ++i)
    {
        BOOL on = self.pressed & (1UL << i);
        CGFloat span = i == 5 ? 54 : 26;
        auto box = NSMakeRect(x,base,span,26);
        panel(box,on ? mint : dark);
        label(keys[i],box,12,on ? dark : white,NSTextAlignmentCenter);
        x += span + 4;
    }
    if (self.help.length)
    {
        CGFloat span = MIN(width-36,680);
        panel(NSMakeRect(width/2-span/2,16,span,30),dark);
        label(self.help,NSMakeRect(width/2-span/2+6,16,span-12,30),12,white,NSTextAlignmentCenter);
    }
}
@end
