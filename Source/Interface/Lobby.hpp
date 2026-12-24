#pragma once
#import <Cocoa/Cocoa.h>

@interface Lobby : NSObject
@property(copy) NSString *alias;
@property(nonatomic,copy) NSString *map;
@property(copy) NSString *status;
@property(copy) NSArray<NSString *> *members;
@property(copy) NSArray<NSString *> *rooms;
@property(copy) NSArray<NSString *> *messages;
@property(copy) NSString *invitation;
@property(copy) void (^changed)(void);
- (void)start:(BOOL)host;
- (void)join:(NSInteger)index;
- (void)answer:(BOOL)accept;
- (void)send:(NSString *)text;
- (void)leave;
@end
