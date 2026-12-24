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
@property(copy) NSString *coordinates;
@property(copy) NSString *replayText;
@property BOOL replayPaused;
@property(copy) NSArray<NSString *> *replayCommands;
- (NSString *)actionAt:(CGFloat)fraction;
- (void)cycleLayout;
- (void)resetLayout;
@end
