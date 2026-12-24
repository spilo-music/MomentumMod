#pragma once
#import <Cocoa/Cocoa.h>

@interface Overlay : NSView
@property(copy) NSString *level;
@property(copy) NSString *message;
@property(copy) NSString *clockText;
@property(copy) NSString *detail;
@property(copy) NSString *help;
@property NSInteger speed;
@property NSUInteger pressed;
@property BOOL crosshair;
@property BOOL editing;
- (NSString *)componentAt:(NSPoint)point;
- (void)move:(NSString *)key to:(NSPoint)point;
@property double replayFraction;
- (void)cycleLayout;
- (void)resetLayout;
@end
