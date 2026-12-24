// ios_launcher/SDLPoPTouchOverlayView.h
// Native iOS 6.0+ ergonomic multi-touch virtual pad overlay for SDLPoP.

#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, SDLPoPControlMode) {
    SDLPoPControlModeErgonomic = 0, // Full-size 8-way D-pad + right-thumb action arc
    SDLPoPControlModeCompact   = 1, // Scaled-down corner pad for maximum viewport visibility
    SDLPoPControlModeHardware  = 2  // Hidden on start (tap top-right PAD pill to summon anytime)
};

@interface SDLPoPTouchOverlayView : UIView

+ (void)installWithMode:(NSInteger)controlMode;
+ (instancetype)sharedOverlay;

@property (nonatomic, assign) SDLPoPControlMode controlMode;
@property (nonatomic, assign) BOOL padHidden;

@end
