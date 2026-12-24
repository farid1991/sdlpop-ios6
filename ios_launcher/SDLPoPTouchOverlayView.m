// ios_launcher/SDLPoPTouchOverlayView.m
// 100% iOS 6.0 SDK compatible ergonomic virtual pad overlay with multi-touch sliding
// 8-way D-Pad, ref-counted SDL2 key injection, and pass-through hit testing.

#import "SDLPoPTouchOverlayView.h"
#import <CoreGraphics/CoreGraphics.h>
#include <math.h>
#include <stdint.h>
#include <string.h>

extern void sdlpop_ios6_send_key(int scancode, int pressed);

// USB HID / SDL2 scancode values (fixed by SDL_scancode.h)
enum {
    kScancodeReturn = 40,
    kScancodeEscape = 41,
    kScancodeSpace  = 44,
    kScancodeF6     = 63,
    kScancodeF9     = 66,
    kScancodeRight  = 79,
    kScancodeLeft   = 80,
    kScancodeDown   = 81,
    kScancodeUp     = 82,
    kScancodeLShift = 225
};

enum {
    kMaskLeft   = 1u << 0,
    kMaskRight  = 1u << 1,
    kMaskUp     = 1u << 2,
    kMaskDown   = 1u << 3,
    kMaskJump   = 1u << 4,
    kMaskAction = 1u << 5,
    kMaskCrouch = 1u << 6,
    kMaskSpace  = 1u << 7,
    kMaskEscape = 1u << 8,
    kMaskSave   = 1u << 9,
    kMaskLoad   = 1u << 10,
    kMaskEnter  = 1u << 11,
    kMaskToggle = 1u << 12
};

static const int kBitCount = 12;
static const int kBitToScancode[12] = {
    kScancodeLeft,   // kMaskLeft
    kScancodeRight,  // kMaskRight
    kScancodeUp,     // kMaskUp
    kScancodeDown,   // kMaskDown
    kScancodeUp,     // kMaskJump (ref-counted with D-Pad Up)
    kScancodeLShift, // kMaskAction
    kScancodeDown,   // kMaskCrouch (ref-counted with D-Pad Down)
    kScancodeSpace,  // kMaskSpace
    kScancodeEscape, // kMaskEscape
    kScancodeF6,     // kMaskSave (Quick Save)
    kScancodeF9,     // kMaskLoad (Quick Load)
    kScancodeReturn  // kMaskEnter
};

static SDLPoPTouchOverlayView *gSharedOverlay = nil;
static NSTimer *gAttachTimer = nil;

@interface SDLPoPTouchOverlayView () {
    CFMutableDictionaryRef _touchMasks;
    int _keyRefCount[256];
    uint32_t _activeMask;

    // Layout geometry (landscape view coordinates)
    CGPoint _dpadCenter;
    CGFloat _dpadRadius;

    CGPoint _jumpCenter;
    CGFloat _jumpRadius;
    CGPoint _actionCenter;
    CGFloat _actionRadius;
    CGPoint _crouchCenter;
    CGFloat _crouchRadius;
    CGRect _spaceRect;

    CGRect _escRect;
    CGRect _saveRect;
    CGRect _loadRect;
    CGRect _enterRect;
    CGRect _toggleRect;
}
@end

@implementation SDLPoPTouchOverlayView

+ (instancetype)sharedOverlay {
    return gSharedOverlay;
}

+ (void)installWithMode:(NSInteger)controlMode {
    if (!gSharedOverlay) {
        gSharedOverlay = [[SDLPoPTouchOverlayView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 480.0f, 320.0f)];
    }
    SDLPoPControlMode mode = (SDLPoPControlMode)MAX(0, MIN(2, controlMode));
    gSharedOverlay.controlMode = mode;
    gSharedOverlay.padHidden = (mode == SDLPoPControlModeHardware);

    if (gAttachTimer) {
        [gAttachTimer invalidate];
        gAttachTimer = nil;
    }

    // Scheduled in NSRunLoopCommonModes so it fires while SDL2 pumps events on iOS
    gAttachTimer = [NSTimer timerWithTimeInterval:0.25
                                           target:self
                                         selector:@selector(onAttachTimerTick:)
                                         userInfo:nil
                                          repeats:YES];
    [[NSRunLoop mainRunLoop] addTimer:gAttachTimer forMode:NSRunLoopCommonModes];
}

+ (UIWindow *)findActiveSDLWindow {
    UIApplication *app = [UIApplication sharedApplication];
    UIWindow *fallback = nil;
    for (UIWindow *win in app.windows) {
        if (win.hidden || !win.rootViewController) {
            continue;
        }
        if ([win.rootViewController isKindOfClass:[UINavigationController class]]) {
            continue;
        }
        NSString *vcName = NSStringFromClass([win.rootViewController class]);
        if ([vcName hasPrefix:@"SDL_"] ||
            [vcName rangeOfString:@"uikit" options:NSCaseInsensitiveSearch].location != NSNotFound) {
            return win;
        }
        if (!fallback && win.windowLevel == UIWindowLevelNormal) {
            fallback = win;
        }
    }
    return fallback;
}

+ (void)onAttachTimerTick:(NSTimer *)timer {
    if (!gSharedOverlay) {
        return;
    }
    UIWindow *sdlWindow = [self findActiveSDLWindow];
    if (!sdlWindow) {
        return;
    }
    UIView *hostView = sdlWindow.rootViewController.view;
    if (!hostView) {
        return;
    }

    BOOL sizeChanged = !CGSizeEqualToSize(gSharedOverlay.bounds.size, hostView.bounds.size);
    if (gSharedOverlay.superview != hostView) {
        [gSharedOverlay releaseAllKeys];
        gSharedOverlay.frame = hostView.bounds;
        gSharedOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [hostView addSubview:gSharedOverlay];
        [gSharedOverlay updateLayoutForSize:hostView.bounds.size];
        [gSharedOverlay setNeedsDisplay];
    } else {
        if (sizeChanged) {
            gSharedOverlay.frame = hostView.bounds;
            [gSharedOverlay updateLayoutForSize:hostView.bounds.size];
            [gSharedOverlay setNeedsDisplay];
        }
        if (hostView.subviews.lastObject != gSharedOverlay) {
            [hostView bringSubviewToFront:gSharedOverlay];
        }
    }
}

- (id)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.opaque = NO;
        self.multipleTouchEnabled = YES;
        self.exclusiveTouch = NO;
        self.userInteractionEnabled = YES;
        self.contentMode = UIViewContentModeRedraw;
        _touchMasks = CFDictionaryCreateMutable(kCFAllocatorDefault, 0, NULL, NULL);
        memset(_keyRefCount, 0, sizeof(_keyRefCount));
        _activeMask = 0;
        [self updateLayoutForSize:frame.size];
    }
    return self;
}

- (void)dealloc {
    [self releaseAllKeys];
    if (_touchMasks) {
        CFRelease(_touchMasks);
        _touchMasks = NULL;
    }
}

- (void)setControlMode:(SDLPoPControlMode)controlMode {
    _controlMode = controlMode;
    [self updateLayoutForSize:self.bounds.size];
    [self setNeedsDisplay];
}

- (void)setPadHidden:(BOOL)padHidden {
    if (_padHidden != padHidden) {
        [self releaseAllKeys];
        _padHidden = padHidden;
        [self setNeedsDisplay];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updateLayoutForSize:self.bounds.size];
}

- (void)updateLayoutForSize:(CGSize)size {
    CGFloat w = size.width > 1.0f ? size.width : 480.0f;
    CGFloat h = size.height > 1.0f ? size.height : 320.0f;

    CGFloat shortSide = MIN(w, h);
    CGFloat baseScale = MAX(0.90f, MIN(1.38f, shortSide / 320.0f));
    CGFloat modeScale = (self.controlMode == SDLPoPControlModeCompact) ? 0.82f : 1.0f;
    CGFloat s = baseScale * modeScale;

    CGFloat marginX = MAX(10.0f, roundf(12.0f * baseScale));
    CGFloat marginBottom = MAX(8.0f, roundf(10.0f * baseScale));
    CGFloat topY = MAX(6.0f, roundf(6.0f * baseScale));
    CGFloat pillH = roundf(24.0f * baseScale);

    // Ergonomic 8-way D-Pad (bottom-left)
    _dpadRadius = roundf(74.0f * s);
    _dpadCenter = CGPointMake(marginX + _dpadRadius, h - marginBottom - _dpadRadius);

    // Right-thumb action arc: JUMP (UP), ACT (LSHIFT), DN (DOWN), SPC (SPACE)
    _jumpRadius   = roundf(32.0f * s);
    _actionRadius = roundf(29.0f * s);
    _crouchRadius = roundf(23.0f * s);

    _jumpCenter   = CGPointMake(w - marginX - _jumpRadius,
                                h - marginBottom - _crouchRadius * 2.0f - roundf(28.0f * s));
    _actionCenter = CGPointMake(_jumpCenter.x - roundf(66.0f * s),
                                _jumpCenter.y + roundf(28.0f * s));
    _crouchCenter = CGPointMake(_jumpCenter.x - roundf(8.0f * s),
                                h - marginBottom - _crouchRadius);

    CGFloat spcW = roundf(54.0f * s);
    CGFloat spcH = roundf(26.0f * s);
    _spaceRect = CGRectMake(_actionCenter.x - spcW * 0.5f + roundf(6.0f * s),
                            _jumpCenter.y - _jumpRadius - spcH + roundf(8.0f * s),
                            spcW, spcH);

    // Top-edge unobtrusive utility strip
    CGFloat escW = roundf(44.0f * baseScale);
    CGFloat savW = roundf(42.0f * baseScale);
    CGFloat ldW  = roundf(38.0f * baseScale);
    CGFloat okW  = roundf(42.0f * baseScale);
    CGFloat padW = roundf(44.0f * baseScale);
    CGFloat gap  = roundf(6.0f * baseScale);

    _escRect    = CGRectMake(marginX, topY, escW, pillH);
    _saveRect   = CGRectMake(CGRectGetMaxX(_escRect) + gap, topY, savW, pillH);
    _loadRect   = CGRectMake(CGRectGetMaxX(_saveRect) + gap, topY, ldW, pillH);

    _toggleRect = CGRectMake(w - marginX - padW, topY, padW, pillH);
    _enterRect  = CGRectMake(_toggleRect.origin.x - gap - okW, topY, okW, pillH);
}

#pragma mark - Hit Testing & Pass-Through

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return ([self maskForPoint:point] != 0);
}

- (uint32_t)maskForPoint:(CGPoint)pt {
    // PAD toggle pill is always tappable so the user can show/hide anytime
    if (CGRectContainsPoint(CGRectInset(_toggleRect, -8.0f, -8.0f), pt)) {
        return kMaskToggle;
    }
    if (self.padHidden) {
        return 0;
    }

    // Top utility pills
    if (CGRectContainsPoint(CGRectInset(_escRect, -6.0f, -6.0f), pt))   return kMaskEscape;
    if (CGRectContainsPoint(CGRectInset(_saveRect, -6.0f, -6.0f), pt))  return kMaskSave;
    if (CGRectContainsPoint(CGRectInset(_loadRect, -6.0f, -6.0f), pt))  return kMaskLoad;
    if (CGRectContainsPoint(CGRectInset(_enterRect, -6.0f, -6.0f), pt)) return kMaskEnter;
    if (CGRectContainsPoint(CGRectInset(_spaceRect, -8.0f, -8.0f), pt)) return kMaskSpace;

    // Right-thumb circular action cluster (with +10pt forgiveness padding)
    CGFloat djx = pt.x - _jumpCenter.x, djy = pt.y - _jumpCenter.y;
    if (djx * djx + djy * djy <= (_jumpRadius + 10.0f) * (_jumpRadius + 10.0f)) {
        return kMaskJump;
    }
    CGFloat dax = pt.x - _actionCenter.x, day = pt.y - _actionCenter.y;
    if (dax * dax + day * day <= (_actionRadius + 10.0f) * (_actionRadius + 10.0f)) {
        return kMaskAction;
    }
    CGFloat dcx = pt.x - _crouchCenter.x, dcy = pt.y - _crouchCenter.y;
    if (dcx * dcx + dcy * dcy <= (_crouchRadius + 9.0f) * (_crouchRadius + 9.0f)) {
        return kMaskCrouch;
    }

    // Ergonomic 8-way D-Pad disc (allows thumb-rolling across diagonals)
    CGFloat dx = pt.x - _dpadCenter.x;
    CGFloat dy = pt.y - _dpadCenter.y;
    CGFloat dist = sqrtf((float)(dx * dx + dy * dy));
    if (dist <= _dpadRadius + 18.0f) {
        CGFloat deadzone = _dpadRadius * 0.18f;
        if (dist < deadzone) {
            return 0;
        }
        // Angle in degrees (-180..180, 0 = Right, -90 = Up, 90 = Down)
        CGFloat angle = atan2f((float)dy, (float)dx) * (180.0f / (float)M_PI);
        uint32_t m = 0;
        // Generous diagonal sectors for effortless running long jumps (UP+RIGHT / UP+LEFT)
        if (angle >= -67.5f && angle <= 67.5f) {
            m |= kMaskRight;
        } else if (angle >= 112.5f || angle <= -112.5f) {
            m |= kMaskLeft;
        }
        if (angle >= -157.5f && angle <= -22.5f) {
            m |= kMaskUp;
        } else if (angle >= 22.5f && angle <= 157.5f) {
            m |= kMaskDown;
        }
        return m;
    }

    return 0;
}

#pragma mark - Multi-Touch Tracking & Ref-Counted Key Injection

- (void)applyMaskDeltaFrom:(uint32_t)oldMask to:(uint32_t)newMask {
    uint32_t removed = oldMask & ~newMask;
    uint32_t added   = newMask & ~oldMask;

    for (int i = 0; i < kBitCount; i++) {
        uint32_t bit = 1u << i;
        int sc = kBitToScancode[i];
        if (removed & bit) {
            if (_keyRefCount[sc] > 0) {
                _keyRefCount[sc]--;
                if (_keyRefCount[sc] == 0) {
                    sdlpop_ios6_send_key(sc, 0);
                }
            }
        }
        if (added & bit) {
            if (_keyRefCount[sc] == 0) {
                sdlpop_ios6_send_key(sc, 1);
            }
            _keyRefCount[sc]++;
        }
    }
    [self recomputeActiveMask];
}

- (void)recomputeActiveMask {
    uint32_t combined = 0;
    CFIndex count = CFDictionaryGetCount(_touchMasks);
    if (count > 0) {
        const void *keys[16];
        const void *vals[16];
        if (count <= 16) {
            CFDictionaryGetKeysAndValues(_touchMasks, keys, vals);
            for (CFIndex i = 0; i < count; i++) {
                combined |= (uint32_t)(uintptr_t)vals[i];
            }
        }
    }
    if (combined != _activeMask) {
        _activeMask = combined;
        [self setNeedsDisplay];
    }
}

- (void)releaseAllKeys {
    for (int sc = 0; sc < 256; sc++) {
        if (_keyRefCount[sc] > 0) {
            _keyRefCount[sc] = 0;
            sdlpop_ios6_send_key(sc, 0);
        }
    }
    if (_touchMasks) {
        CFDictionaryRemoveAllValues(_touchMasks);
    }
    if (_activeMask != 0) {
        _activeMask = 0;
        [self setNeedsDisplay];
    }
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) {
        CGPoint pt = [touch locationInView:self];
        uint32_t newMask = [self maskForPoint:pt];
        if (newMask == kMaskToggle) {
            // Instant show/hide toggle without forwarding a key event
            self.padHidden = !self.padHidden;
            return;
        }
        const void *key = (__bridge const void *)touch;
        CFDictionarySetValue(_touchMasks, key, (const void *)(uintptr_t)newMask);
        [self applyMaskDeltaFrom:0 to:newMask];
    }
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) {
        const void *key = (__bridge const void *)touch;
        uint32_t oldMask = 0;
        if (CFDictionaryContainsKey(_touchMasks, key)) {
            oldMask = (uint32_t)(uintptr_t)CFDictionaryGetValue(_touchMasks, key);
        }
        CGPoint pt = [touch locationInView:self];
        uint32_t newMask = [self maskForPoint:pt];
        // Never trigger toggle or steal a non-toggle drag into toggle
        if (newMask == kMaskToggle) {
            newMask = 0;
        }
        if (newMask != oldMask) {
            CFDictionarySetValue(_touchMasks, key, (const void *)(uintptr_t)newMask);
            [self applyMaskDeltaFrom:oldMask to:newMask];
        }
    }
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    for (UITouch *touch in touches) {
        const void *key = (__bridge const void *)touch;
        if (CFDictionaryContainsKey(_touchMasks, key)) {
            uint32_t oldMask = (uint32_t)(uintptr_t)CFDictionaryGetValue(_touchMasks, key);
            CFDictionaryRemoveValue(_touchMasks, key);
            [self applyMaskDeltaFrom:oldMask to:0];
        }
    }
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    [self touchesEnded:touches withEvent:event];
}

#pragma mark - Vector Drawing (iOS 6 CoreGraphics)

- (void)drawRect:(CGRect)rect {
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) {
        return;
    }

    // Always draw subtle top-right PAD toggle pill so user can summon/dismiss controls
    [self drawPillInRect:_toggleRect
                   label:(self.padHidden ? @"PAD+" : @"PAD")
                  active:NO
                  subtle:self.padHidden
                 context:ctx];

    if (self.padHidden) {
        return;
    }

    // Top utility pills
    [self drawPillInRect:_escRect   label:@"ESC" active:(_activeMask & kMaskEscape) != 0 subtle:NO context:ctx];
    [self drawPillInRect:_saveRect  label:@"SAV" active:(_activeMask & kMaskSave)   != 0 subtle:NO context:ctx];
    [self drawPillInRect:_loadRect  label:@"LD"  active:(_activeMask & kMaskLoad)   != 0 subtle:NO context:ctx];
    [self drawPillInRect:_enterRect label:@"OK"  active:(_activeMask & kMaskEnter)  != 0 subtle:NO context:ctx];

    // Ergonomic 8-way D-Pad
    [self drawDPadWithContext:ctx];

    // Right-thumb action cluster
    [self drawPillInRect:_spaceRect label:@"TIME" active:(_activeMask & kMaskSpace) != 0 subtle:NO context:ctx];
    [self drawCircleButtonAt:_jumpCenter
                      radius:_jumpRadius
                       label:@"JUMP"
                      accent:YES
                      active:(_activeMask & kMaskJump) != 0
                     context:ctx];
    [self drawCircleButtonAt:_actionCenter
                      radius:_actionRadius
                       label:@"ACT"
                      accent:NO
                      active:(_activeMask & kMaskAction) != 0
                     context:ctx];
    [self drawCircleButtonAt:_crouchCenter
                      radius:_crouchRadius
                       label:@"DN"
                      accent:NO
                      active:(_activeMask & kMaskCrouch) != 0
                     context:ctx];
}

- (void)drawDPadWithContext:(CGContextRef)ctx {
    CGRect outer = CGRectMake(_dpadCenter.x - _dpadRadius, _dpadCenter.y - _dpadRadius,
                              _dpadRadius * 2.0f, _dpadRadius * 2.0f);

    // Translucent obsidian base disc
    CGContextSaveGState(ctx);
    CGContextSetRGBFillColor(ctx, 0.05f, 0.07f, 0.12f, 0.36f);
    CGContextAddEllipseInRect(ctx, outer);
    CGContextFillPath(ctx);

    CGContextSetRGBStrokeColor(ctx, 0.88f, 0.91f, 0.95f, 0.28f);
    CGContextSetLineWidth(ctx, 1.5f);
    CGContextAddEllipseInRect(ctx, CGRectInset(outer, 0.75f, 0.75f));
    CGContextStrokePath(ctx);

    // Center hub ring
    CGFloat hubR = _dpadRadius * 0.24f;
    CGRect hub = CGRectMake(_dpadCenter.x - hubR, _dpadCenter.y - hubR, hubR * 2.0f, hubR * 2.0f);
    CGContextSetRGBFillColor(ctx, 0.08f, 0.10f, 0.16f, 0.50f);
    CGContextAddEllipseInRect(ctx, hub);
    CGContextFillPath(ctx);

    // Four directional illuminated chevrons/triangles
    CGFloat arrowDist = _dpadRadius * 0.62f;
    CGFloat arrowSize = _dpadRadius * 0.22f;

    [self drawDirectionArrowAt:CGPointMake(_dpadCenter.x, _dpadCenter.y - arrowDist)
                          size:arrowSize
                         angle:-(CGFloat)M_PI_2
                        active:(_activeMask & kMaskUp) != 0
                       context:ctx];
    [self drawDirectionArrowAt:CGPointMake(_dpadCenter.x, _dpadCenter.y + arrowDist)
                          size:arrowSize
                         angle:(CGFloat)M_PI_2
                        active:(_activeMask & kMaskDown) != 0
                       context:ctx];
    [self drawDirectionArrowAt:CGPointMake(_dpadCenter.x - arrowDist, _dpadCenter.y)
                          size:arrowSize
                         angle:(CGFloat)M_PI
                        active:(_activeMask & kMaskLeft) != 0
                       context:ctx];
    [self drawDirectionArrowAt:CGPointMake(_dpadCenter.x + arrowDist, _dpadCenter.y)
                          size:arrowSize
                         angle:0.0f
                        active:(_activeMask & kMaskRight) != 0
                       context:ctx];

    // Subtle diagonal indicator dots so players know running jumps (UP+L/R) are supported
    CGFloat diagDist = _dpadRadius * 0.68f;
    CGFloat dotR = MAX(2.5f, _dpadRadius * 0.045f);
    CGFloat diag = diagDist * 0.7071f;
    struct { CGFloat x, y; BOOL on; } dots[4] = {
        { _dpadCenter.x - diag, _dpadCenter.y - diag, (_activeMask & (kMaskUp | kMaskLeft)) == (kMaskUp | kMaskLeft) },
        { _dpadCenter.x + diag, _dpadCenter.y - diag, (_activeMask & (kMaskUp | kMaskRight)) == (kMaskUp | kMaskRight) },
        { _dpadCenter.x - diag, _dpadCenter.y + diag, (_activeMask & (kMaskDown | kMaskLeft)) == (kMaskDown | kMaskLeft) },
        { _dpadCenter.x + diag, _dpadCenter.y + diag, (_activeMask & (kMaskDown | kMaskRight)) == (kMaskDown | kMaskRight) }
    };
    for (int i = 0; i < 4; i++) {
        CGRect dr = CGRectMake(dots[i].x - dotR, dots[i].y - dotR, dotR * 2.0f, dotR * 2.0f);
        if (dots[i].on) {
            CGContextSetRGBFillColor(ctx, 0.98f, 0.75f, 0.14f, 0.95f);
        } else {
            CGContextSetRGBFillColor(ctx, 0.88f, 0.91f, 0.95f, 0.20f);
        }
        CGContextAddEllipseInRect(ctx, dr);
        CGContextFillPath(ctx);
    }

    CGContextRestoreGState(ctx);
}

- (void)drawDirectionArrowAt:(CGPoint)center
                        size:(CGFloat)size
                       angle:(CGFloat)angle
                      active:(BOOL)active
                     context:(CGContextRef)ctx {
    CGContextSaveGState(ctx);
    CGContextTranslateCTM(ctx, center.x, center.y);
    CGContextRotateCTM(ctx, angle);

    if (active) {
        CGContextSetRGBFillColor(ctx, 0.96f, 0.62f, 0.04f, 0.88f);
        CGContextSetRGBStrokeColor(ctx, 1.0f, 0.88f, 0.45f, 0.95f);
    } else {
        CGContextSetRGBFillColor(ctx, 0.88f, 0.91f, 0.95f, 0.28f);
        CGContextSetRGBStrokeColor(ctx, 0.95f, 0.97f, 1.0f, 0.35f);
    }
    CGContextSetLineWidth(ctx, 1.2f);
    CGContextMoveToPoint(ctx, size, 0.0f);
    CGContextAddLineToPoint(ctx, -size * 0.75f, -size * 0.82f);
    CGContextAddLineToPoint(ctx, -size * 0.45f, 0.0f);
    CGContextAddLineToPoint(ctx, -size * 0.75f, size * 0.82f);
    CGContextClosePath(ctx);
    CGContextDrawPath(ctx, kCGPathFillStroke);

    CGContextRestoreGState(ctx);
}

- (void)drawCircleButtonAt:(CGPoint)center
                    radius:(CGFloat)radius
                     label:(NSString *)label
                    accent:(BOOL)accent
                    active:(BOOL)active
                   context:(CGContextRef)ctx {
    CGRect r = CGRectMake(center.x - radius, center.y - radius, radius * 2.0f, radius * 2.0f);
    CGContextSaveGState(ctx);

    if (active) {
        CGContextSetRGBFillColor(ctx, 0.96f, 0.62f, 0.04f, 0.56f);
        CGContextSetRGBStrokeColor(ctx, 0.99f, 0.82f, 0.35f, 0.95f);
    } else if (accent) {
        CGContextSetRGBFillColor(ctx, 0.47f, 0.27f, 0.03f, 0.44f);
        CGContextSetRGBStrokeColor(ctx, 0.96f, 0.62f, 0.04f, 0.68f);
    } else {
        CGContextSetRGBFillColor(ctx, 0.06f, 0.08f, 0.14f, 0.44f);
        CGContextSetRGBStrokeColor(ctx, 0.88f, 0.91f, 0.95f, 0.38f);
    }

    CGContextAddEllipseInRect(ctx, r);
    CGContextFillPath(ctx);
    CGContextSetLineWidth(ctx, active ? 2.2f : 1.5f);
    CGContextAddEllipseInRect(ctx, CGRectInset(r, 1.0f, 1.0f));
    CGContextStrokePath(ctx);

    UIFont *font = [UIFont boldSystemFontOfSize:MAX(10.0f, roundf(radius * 0.36f))];
    CGSize textSize = [label sizeWithFont:font];
    CGRect textRect = CGRectMake(center.x - radius, center.y - textSize.height * 0.5f,
                                 radius * 2.0f, textSize.height);
    if (active) {
        [[UIColor whiteColor] setFill];
    } else if (accent) {
        [[UIColor colorWithRed:0.99f green:0.86f blue:0.52f alpha:0.92f] setFill];
    } else {
        [[UIColor colorWithWhite:0.94f alpha:0.88f] setFill];
    }
    [label drawInRect:textRect
             withFont:font
        lineBreakMode:NSLineBreakByClipping
            alignment:NSTextAlignmentCenter];

    CGContextRestoreGState(ctx);
}

- (void)drawPillInRect:(CGRect)rect
                 label:(NSString *)label
                active:(BOOL)active
                subtle:(BOOL)subtle
               context:(CGContextRef)ctx {
    CGContextSaveGState(ctx);
    CGFloat cr = MIN(rect.size.height * 0.5f, 8.0f);
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:cr];

    if (active) {
        [[UIColor colorWithRed:0.96f green:0.62f blue:0.04f alpha:0.58f] setFill];
        [[UIColor colorWithRed:0.99f green:0.82f blue:0.35f alpha:0.95f] setStroke];
    } else if (subtle) {
        [[UIColor colorWithRed:0.05f green:0.07f blue:0.12f alpha:0.32f] setFill];
        [[UIColor colorWithWhite:0.88f alpha:0.28f] setStroke];
    } else {
        [[UIColor colorWithRed:0.06f green:0.08f blue:0.14f alpha:0.44f] setFill];
        [[UIColor colorWithWhite:0.88f alpha:0.34f] setStroke];
    }
    path.lineWidth = active ? 1.8f : 1.1f;
    [path fill];
    [path stroke];

    UIFont *font = [UIFont boldSystemFontOfSize:MAX(9.5f, roundf(rect.size.height * 0.42f))];
    CGSize textSize = [label sizeWithFont:font];
    CGRect textRect = CGRectMake(rect.origin.x,
                                 rect.origin.y + (rect.size.height - textSize.height) * 0.5f,
                                 rect.size.width, textSize.height);
    [[UIColor colorWithWhite:(subtle ? 0.90f : 0.96f) alpha:(subtle ? 0.72f : 0.92f)] setFill];
    [label drawInRect:textRect
             withFont:font
        lineBreakMode:NSLineBreakByClipping
            alignment:NSTextAlignmentCenter];

    CGContextRestoreGState(ctx);
}

@end
