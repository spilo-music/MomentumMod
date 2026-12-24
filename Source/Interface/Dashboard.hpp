#pragma once
#import <Cocoa/Cocoa.h>

@class Overlay;
@interface Dashboard : NSView
@property(nonatomic,weak) Overlay *hud;
@property(copy) NSString *page;
@property(copy) NSString *map;
@property(copy) NSString *current;
@property(copy) NSArray<NSString *> *maps;
@property(copy) NSString *profile;
@property(copy) NSString *notice;
@property(copy) NSDictionary *result;
@property(copy) void (^command)(NSString *);
@property BOOL playing;
@property BOOL uploading;
@property NSInteger track;
- (void)show:(NSString *)page;
- (void)handle:(NSEvent *)event;
- (void)refresh;
@end
