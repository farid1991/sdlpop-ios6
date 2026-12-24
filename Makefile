# Theos Makefile for NagyD/SDLPoP (iOS 6 32-bit + Native Objective-C Launcher)
# Target: armv7 armv7s · iPhoneOS 6.1 SDK (Deployment Target 6.0)

TARGET := iphone:clang:6.1:6.0
ARCHS := armv7 armv7s
THEOS_PACKAGE_DIR_NAME := packages
PACKAGE_FORMAT := deb

include $(THEOS)/makefiles/common.mk

# Populated by scripts/build_theos_ios6.sh (falls back to wildcard if edited manually)
-include sdlpop_sources.mk
SDLPOP_C_FILES ?= $(wildcard sdlpop_src/*.c)

APPLICATION_NAME := SDLPoP

SDLPoP_FILES := \
	ios_launcher/main.m \
	ios_launcher/LauncherAppDelegate.m \
	ios_launcher/LauncherViewController.m \
	ios_launcher/SDLPoPBridge.m \
	ios_launcher/SDLPoPTouchOverlayView.m \
	ios_launcher/SDLPoP_iOS6_Entry.c \
	$(SDLPOP_C_FILES)

SDLPoP_FRAMEWORKS := \
	UIKit \
	Foundation \
	CoreGraphics \
	QuartzCore \
	OpenGLES \
	AudioToolbox \
	CoreAudio \
	AVFoundation \
	CoreMotion \
	ImageIO \
	MobileCoreServices

SDLPoP_CFLAGS := \
	-std=gnu99 \
	-O2 \
	-miphoneos-version-min=6.0 \
	-DSDL_MAIN_HANDLED=1 \
	-DIOS6_LAUNCHER=1 \
	-DIOS6_TOUCH_OVERLAY=1 \
	-DTARGET_OS_TV=0 \
	-DTARGET_OS_WATCH=0 \
	-DTARGET_OS_IOS=1 \
	-DTARGET_OS_SIMULATOR=0 \
	-Isdlpop_src \
	-Ideps/ios6/include \
	-Ideps/ios6/include/SDL2 \
	-Wno-unused-result \
	-Wno-deprecated-declarations \
	-Wno-macro-redefined \
	-Wno-undef-prefix \
	-Wno-error=undef-prefix \
	-Wno-error

SDLPoP_OBJCFLAGS := \
	-fobjc-arc \
	-miphoneos-version-min=6.0 \
	-DIOS6_LAUNCHER=1 \
	-DIOS6_TOUCH_OVERLAY=1 \
	-DTARGET_OS_TV=0 \
	-DTARGET_OS_WATCH=0 \
	-DTARGET_OS_IOS=1 \
	-DTARGET_OS_SIMULATOR=0 \
	-Iios_launcher \
	-Ideps/ios6/include \
	-Ideps/ios6/include/SDL2 \
	-Wno-undef-prefix \
	-Wno-error=undef-prefix

SDLPoP_LDFLAGS := \
	-miphoneos-version-min=6.0 \
	-Ldeps/ios6/lib \
	-lSDL2 \
	-lSDL2_image \
	-liconv \
	-lz

SDLPoP_CODESIGN_FLAGS := -Sentitlements.plist

include $(THEOS_MAKE_PATH)/application.mk

after-stage::
	@mkdir -p "$(THEOS_STAGING_DIR)/Applications/SDLPoP.app/data"
	@mkdir -p "$(THEOS_STAGING_DIR)/Applications/SDLPoP.app/mods"
	@if [ -d "sdlpop_assets/data" ]; then cp -R sdlpop_assets/data/* "$(THEOS_STAGING_DIR)/Applications/SDLPoP.app/data/"; fi
	@if [ -d "sdlpop_assets/mods" ]; then cp -R sdlpop_assets/mods/* "$(THEOS_STAGING_DIR)/Applications/SDLPoP.app/mods/"; fi
	@cp Resources/SDLPoP.ini "$(THEOS_STAGING_DIR)/Applications/SDLPoP.app/SDLPoP.ini"
	@if ls Resources/*.png >/dev/null 2>&1; then cp -f Resources/*.png "$(THEOS_STAGING_DIR)/Applications/SDLPoP.app/"; fi
	@echo "Staged SDLPoP.app for package (armv7 armv7s)"
