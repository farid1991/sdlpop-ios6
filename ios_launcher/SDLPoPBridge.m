// ios_launcher/SDLPoPBridge.m
// Bridges Objective-C Launcher configuration to SDLPoP C runtime on iOS 6 (32-bit).

#import "SDLPoPBridge.h"
#import "SDLPoPTouchOverlayView.h"
#include <unistd.h>
#include <stdlib.h>
#include <string.h>

extern int sdlpop_ios6_entry(int argc, char *argv[], int control_mode);

static NSString *const kSDLPoPDataDirectory = @"/var/mobile/Documents/SDLPoP";

@implementation SDLPoPBridge

+ (NSString *)documentsDirectoryPath {
    return kSDLPoPDataDirectory;
}

+ (void)prepareWritableWorkspaceIfNeeded {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *docs = [self documentsDirectoryPath];
    NSString *bundlePath = [[NSBundle mainBundle] bundlePath];

    if (![fm fileExistsAtPath:docs]) {
        [fm createDirectoryAtPath:docs withIntermediateDirectories:YES attributes:nil error:nil];
    }

    NSArray *dirsToCopy = @[ @"data", @"mods" ];
    for (NSString *dirName in dirsToCopy) {
        NSString *dst = [docs stringByAppendingPathComponent:dirName];
        NSString *src = [bundlePath stringByAppendingPathComponent:dirName];
        if (![fm fileExistsAtPath:dst] && [fm fileExistsAtPath:src]) {
            [fm copyItemAtPath:src toPath:dst error:nil];
        } else if (![fm fileExistsAtPath:dst]) {
            [fm createDirectoryAtPath:dst withIntermediateDirectories:YES attributes:nil error:nil];
        }
    }

    NSArray *writableDirs = @[ @"replays", @"screenshots" ];
    for (NSString *dirName in writableDirs) {
        NSString *dst = [docs stringByAppendingPathComponent:dirName];
        if (![fm fileExistsAtPath:dst]) {
            [fm createDirectoryAtPath:dst withIntermediateDirectories:YES attributes:nil error:nil];
        }
    }

    NSString *iniDst = [docs stringByAppendingPathComponent:@"SDLPoP.ini"];
    NSString *iniSrc = [bundlePath stringByAppendingPathComponent:@"SDLPoP.ini"];
    if (![fm fileExistsAtPath:iniDst] && [fm fileExistsAtPath:iniSrc]) {
        [fm copyItemAtPath:iniSrc toPath:iniDst error:nil];
    }
}

+ (NSArray *)discoveredModFolders {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *modsDir = [[self documentsDirectoryPath] stringByAppendingPathComponent:@"mods"];
    NSArray *entries = [fm contentsOfDirectoryAtPath:modsDir error:nil];
    NSMutableArray *folders = [NSMutableArray array];

    for (NSString *name in entries) {
        if ([name hasPrefix:@"."]) continue;
        NSString *fullPath = [modsDir stringByAppendingPathComponent:name];
        BOOL isDir = NO;
        if ([fm fileExistsAtPath:fullPath isDirectory:&isDir] && isDir) {
            [folders addObject:name];
        }
    }
    [folders sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    return folders;
}

+ (void)writeDisplaySettingsWithHardwareAccel:(BOOL)hwAccel
                           correctAspectRatio:(BOOL)aspectRatio
                               integerScaling:(BOOL)integerScaling
                                  scalingType:(NSString *)scalingType
                                  enableSound:(BOOL)enableSound
                                  enableMusic:(BOOL)enableMusic
                                 enableReplay:(BOOL)enableReplay {
    NSString *iniPath = [[self documentsDirectoryPath] stringByAppendingPathComponent:@"SDLPoP.ini"];
    NSString *existing = [NSString stringWithContentsOfFile:iniPath encoding:NSUTF8StringEncoding error:nil];
    if (!existing) {
        existing = @"[General]\n";
    }

    NSDictionary *overrides = @{
        @"use_hardware_acceleration": hwAccel ? @"true" : @"false",
        @"use_correct_aspect_ratio": aspectRatio ? @"true" : @"false",
        @"use_integer_scaling": integerScaling ? @"true" : @"false",
        @"scaling_type": scalingType ?: @"sharp",
        @"enable_sound": enableSound ? @"true" : @"false",
        @"enable_music": enableMusic ? @"true" : @"false",
        @"enable_replay": enableReplay ? @"true" : @"false",
        @"start_fullscreen": @"true"
    };

    NSMutableArray *lines = [[existing componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]] mutableCopy];
    NSMutableSet *updatedKeys = [NSMutableSet set];

    for (NSUInteger i = 0; i < lines.count; i++) {
        NSString *trimmed = [lines[i] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (trimmed.length == 0 || [trimmed hasPrefix:@";"] || [trimmed hasPrefix:@"["]) {
            continue;
        }
        NSRange eq = [trimmed rangeOfString:@"="];
        if (eq.location != NSNotFound) {
            NSString *key = [[trimmed substringToIndex:eq.location] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
            if (overrides[key]) {
                lines[i] = [NSString stringWithFormat:@"%@ = %@", key, overrides[key]];
                [updatedKeys addObject:key];
            }
        }
    }

    for (NSString *key in overrides) {
        if (![updatedKeys containsObject:key]) {
            [lines addObject:[NSString stringWithFormat:@"%@ = %@", key, overrides[key]]];
        }
    }

    NSString *output = [lines componentsJoinedByString:@"\n"];
    [output writeToFile:iniPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

+ (void)launchEngineWithArguments:(NSArray *)arguments
                      controlMode:(NSInteger)controlMode {
    NSString *docs = [self documentsDirectoryPath];
    chdir([docs fileSystemRepresentation]);

    int argc = (int)arguments.count + 1;
    char **argv = (char **)calloc((size_t)(argc + 1), sizeof(char *));
    argv[0] = strdup("prince");

    for (NSUInteger i = 0; i < arguments.count; i++) {
        NSString *arg = arguments[i];
        argv[i + 1] = strdup([arg UTF8String]);
    }
    argv[argc] = NULL;

    // Schedule attachment of ergonomic iOS 6 visual pad overlay onto SDL2's window
    [SDLPoPTouchOverlayView installWithMode:controlMode];

    sdlpop_ios6_entry(argc, argv, (int)controlMode);
}

@end
