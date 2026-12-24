// ios_launcher/LauncherAppDelegate.m
// Manages transition from native iOS 6 UIKit Launcher into SDL2/SDLPoP loop.

#import "LauncherAppDelegate.h"
#import "LauncherViewController.h"
#import "SDLPoPBridge.h"

@implementation LauncherAppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[[UIScreen mainScreen] bounds]];
    self.window.backgroundColor = [UIColor blackColor];

    LauncherViewController *launcherVC = [[LauncherViewController alloc] initWithStyle:UITableViewStyleGrouped];
    launcherVC.delegate = self;

    self.navigationController = [[UINavigationController alloc] initWithRootViewController:launcherVC];
    self.navigationController.navigationBar.barStyle = UIBarStyleBlackOpaque;

    self.window.rootViewController = self.navigationController;
    [self.window makeKeyAndVisible];
    return YES;
}

- (void)startSDLPoPEngineWithArguments:(NSArray *)arguments
                           controlMode:(NSInteger)controlMode {
    [[UIApplication sharedApplication] setStatusBarHidden:YES withAnimation:UIStatusBarAnimationFade];
    [[UIApplication sharedApplication] setIdleTimerDisabled:YES];

    // Release launcher root view so SDL2's SDL_CreateWindow owns the key UIWindow
    self.window.rootViewController = nil;
    self.window.hidden = YES;

    dispatch_async(dispatch_get_main_queue(), ^{
        [SDLPoPBridge launchEngineWithArguments:arguments
                                    controlMode:controlMode];
    });
}

@end
