#import "Runtime.hpp"
#import <JavaScriptCore/JavaScriptCore.h>

@implementation PanelRuntime
{
    JSValue *runtime;
    NSDictionary *cached;
    NSString *lastKey;
}

- (instancetype)init
{
    if (!(self = [super init])) return nil;
    NSBundle *bundle = NSBundle.mainBundle;
    NSString *path = [bundle pathForResource:@"Panels" ofType:@"json"];
    if (!path) return nil;
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return nil;
    NSDictionary *package = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![package isKindOfClass:NSDictionary.class] || ![package[@"version"] isEqual:@1]) return nil;
    NSDictionary *layouts = package[@"layouts"];
    if (![layouts isKindOfClass:NSDictionary.class] || ![package[@"loading"] isKindOfClass:NSString.class]) return nil;
    _layoutCount = layouts.count;
    NSMutableDictionary *active = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"pages/main-menu/main-menu",@"pages/loading-screen",@"pages/settings/settings",@"hud/replay-controls"])
    {
        if (!layouts[key]) return nil;
        active[key] = layouts[key];
    }
    JSContext *context = [JSContext new];
    __block BOOL failed = NO;
    context.exceptionHandler = ^(JSContext *vm,JSValue *exception)
    {
        failed = YES;
        NSLog(@"Panel runtime error: %@",exception);
    };
    NSString *script = [NSString stringWithContentsOfFile:[bundle pathForResource:@"Runtime" ofType:@"js"]
                                                encoding:NSUTF8StringEncoding error:nil];
    if (!script) return nil;
    [context evaluateScript:script];
    JSValue *module = [context evaluateScript:[NSString stringWithFormat:
        @"(function(exports,require,$,GameModeAPI,MapCacheAPI){\n%@\n})",package[@"loading"]]];
    runtime = [context[@"createRuntime"] callWithArguments:@[active]];
    [runtime invokeMethod:@"mount" withArguments:@[module]];
    _navigation = [[runtime invokeMethod:@"navigation" withArguments:@[]] toDictionary];
    if (failed || ![_navigation[@"top"] count] || ![_navigation[@"side"] count]) return nil;
    return self;
}

- (NSDictionary *)loading:(NSString *)map mode:(NSString *)mode uploading:(BOOL)uploading
{
    NSString *key = [NSString stringWithFormat:@"%@.%@.%d",map,mode,uploading];
    if (![key isEqual:lastKey])
    {
        NSDictionary *metadata = @{@"author":@"Momentum Mod",@"stages":@0,
                                   @"bonuses":@([map isEqual:@"TriggerTests"] ? 2 : 0)};
        cached = [[runtime invokeMethod:@"loading" withArguments:@[map,mode,@(uploading),metadata]] toDictionary];
        lastKey = key;
    }
    return cached;
}
@end
