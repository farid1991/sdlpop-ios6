// ios_launcher/SDLPoPBridge.h
// Prepares /var/mobile/Documents/SDLPoP workspace, updates SDLPoP.ini, and invokes C engine entry.

#import <Foundation/Foundation.h>

@interface SDLPoPBridge : NSObject

+ (NSString *)documentsDirectoryPath;
+ (void)prepareWritableWorkspaceIfNeeded;
+ (NSArray *)discoveredModFolders;

+ (void)writeDisplaySettingsWithHardwareAccel:(BOOL)hwAccel
                           correctAspectRatio:(BOOL)aspectRatio
                               integerScaling:(BOOL)integerScaling
                                  scalingType:(NSString *)scalingType
                                  enableSound:(BOOL)enableSound
                                  enableMusic:(BOOL)enableMusic
                                 enableReplay:(BOOL)enableReplay;

+ (void)launchEngineWithArguments:(NSArray *)arguments
                      controlMode:(NSInteger)controlMode;

@end
