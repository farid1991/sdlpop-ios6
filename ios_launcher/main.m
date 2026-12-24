// ios_launcher/main.m
// Boots UIKit Launcher before handing control to SDLPoP engine.

#import <UIKit/UIKit.h>
#import "LauncherAppDelegate.h"

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([LauncherAppDelegate class]));
    }
}
