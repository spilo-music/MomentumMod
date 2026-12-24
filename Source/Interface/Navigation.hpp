#pragma once
#import <Cocoa/Cocoa.h>

namespace Navigation
{
inline NSDictionary *Configuration()
{
    static NSDictionary *data = [NSDictionary dictionaryWithContentsOfFile:
        [NSBundle.mainBundle pathForResource:@"Panorama" ofType:@"plist"]];
    return data;
}

inline CGFloat Dimension(NSString *key)
{
    return ceil([Configuration()[@"Dimensions"][key] doubleValue]*720./1080.);
}

inline int Color(NSString *key)
{
    return [Configuration()[@"Palette"][key] intValue];
}

inline void Heading(NSString *text, CGFloat x, CGFloat y, CGFloat size, CGFloat width, NSColor *color)
{
    auto font = [NSFont fontWithName:@"AvenirNextCondensed-Bold" size:size] ?: [NSFont boldSystemFontOfSize:size];
    auto format = [NSMutableParagraphStyle new];
    format.lineBreakMode = NSLineBreakByTruncatingTail;
    [text.uppercaseString drawInRect:NSMakeRect(x,y,width,size*1.6) withAttributes:@{NSFontAttributeName:font,
         NSForegroundColorAttributeName:color,NSKernAttributeName:@.75,NSParagraphStyleAttributeName:format}];
}

inline void Icon(NSString *name, CGFloat x, CGFloat y, CGFloat size, NSColor *color)
{
    auto image = [NSImage imageWithSystemSymbolName:name accessibilityDescription:nil];
    if (@available(macOS 12.0, *))
        image = [image imageWithSymbolConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[color]]];
    if (!image) return;
    CGFloat factor = size / MAX(image.size.width,image.size.height);
    CGFloat w=image.size.width*factor, h=image.size.height*factor;
    [image drawInRect:NSMakeRect(x-w/2,y-h/2,w,h) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
             fraction:1 respectFlipped:YES hints:nil];
}

inline void Fade(NSRect rect, NSColor *a, NSColor *b, CGFloat angle)
{
    [[[NSGradient alloc] initWithStartingColor:a endingColor:b] drawInRect:rect angle:angle];
}
}
