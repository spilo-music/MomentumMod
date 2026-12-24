#pragma once
#import <Foundation/Foundation.h>

@interface PanelRuntime : NSObject
@property(readonly) NSDictionary *navigation;
@property(readonly) NSUInteger layoutCount;
- (NSDictionary *)loading:(NSString *)map mode:(NSString *)mode uploading:(BOOL)uploading;
@end
