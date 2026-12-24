// ios_launcher/LauncherViewController.h
// Native iOS 6 UITableViewController for selecting mods, display settings, and CLI flags.

#import <UIKit/UIKit.h>

@class LauncherAppDelegate;

@interface LauncherViewController : UITableViewController <UITextFieldDelegate, UIAlertViewDelegate>

@property (nonatomic, weak) LauncherAppDelegate *delegate;

@end
