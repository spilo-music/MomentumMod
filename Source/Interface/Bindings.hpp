#pragma once
#import <Cocoa/Cocoa.h>

inline NSArray<NSNumber *> *MovementKeys()
{
    return @[@13,@0,@1,@2,@49,@8];
}

inline NSArray<NSNumber *> *AssignedKeys()
{
    auto values = [NSUserDefaults.standardUserDefaults arrayForKey:@"MovementKeys"];
    return values.count == 6 ? values : MovementKeys();
}

inline NSUInteger MovementCode(NSUInteger code)
{
    NSUInteger index = [AssignedKeys() indexOfObject:@(code)];
    if (index != NSNotFound) return MovementKeys()[index].unsignedIntegerValue;
    if ([MovementKeys() containsObject:@(code)]) return 128;
    return code;
}

inline NSString *KeyTitle(NSNumber *key)
{
    NSDictionary *names = @{@13:@"W",@0:@"A",@1:@"S",@2:@"D",@49:@"Space",@8:@"C",@123:@"←",@124:@"→",
                             @125:@"↓",@126:@"↑",@3:@"F",@5:@"G",@6:@"Z",@7:@"X",@16:@"Y",@17:@"T",
                             @32:@"U",@34:@"I",@31:@"O",@38:@"J"};
    return names[key];
}
