#pragma once
#import <Foundation/Foundation.h>

inline NSString *MapDirectory()
{
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/Momentum/Maps"];
}

inline NSString *MapResource(NSString *name, NSString *extension)
{
    if (!name.length || ![name.lastPathComponent isEqual:name]) return nil;
    NSString *file = [NSBundle.mainBundle pathForResource:name ofType:extension];
    if (file) return file;
    file = [MapDirectory() stringByAppendingPathComponent:[name stringByAppendingPathExtension:extension]];
    return [NSFileManager.defaultManager fileExistsAtPath:file] ? file : nil;
}

inline NSArray<NSString *> *InstalledMaps()
{
    NSMutableArray *names = [@[@"TriggerTests",@"CubemapTest",@"ShaderTest"] mutableCopy];
    NSArray *files = [NSFileManager.defaultManager contentsOfDirectoryAtPath:MapDirectory() error:nil];
    for (NSString *file in [files sortedArrayUsingSelector:@selector(localizedStandardCompare:)])
    {
        if (![file.pathExtension isEqual:@"bsp"] || [file hasPrefix:@"."]) continue;
        NSString *name = file.stringByDeletingPathExtension;
        if (![names containsObject:name] && MapResource(name,@"pack")) [names addObject:name];
    }
    return names;
}
