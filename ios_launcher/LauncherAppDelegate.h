// ios_launcher/LauncherAppDelegate.h
// iOS 6.0+ compatible UIApplicationDelegate for SDLPoP Launcher

#import <UIKit/UIKit.h>

@interface LauncherAppDelegate : UIResponder <UIApplicationDelegate>

@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UINavigationController *navigationController;

- (void)startSDLPoPEngineWithArguments:(NSArray *)arguments
                           controlMode:(NSInteger)controlMode;

@end
