// ios_launcher/SDLPoP_iOS6_Entry.c
// Initializes SDL2 in SDL_MAIN_HANDLED mode, injects virtual pad key states+events,
// and enters patched sdlpop_upstream_main().

#ifndef SDL_MAIN_HANDLED
#define SDL_MAIN_HANDLED 1
#endif
#include "SDL.h"
#include <Availability.h>
#include <OpenGLES/ES2/gl.h>

extern int sdlpop_upstream_main(int argc, char *argv[]);
extern int SDL_SendKeyboardKey(Uint8 state, SDL_Scancode scancode);

// iOS 6.1 SDK compatibility stubs for SDL2 2.0.5 (weak so strong defs win if present).
// 1. Joystick backend stubs (GameController.framework was introduced in iOS 7.0).
// 2. OpenGL ES 3 entry stubs (SDL_uikitopenglview.m only calls them on ES3 contexts; iOS 6 runs ES2).
#if defined(__IPHONE_OS_VERSION_MIN_REQUIRED) && __IPHONE_OS_VERSION_MIN_REQUIRED < 70000
#define IOS6_WEAK __attribute__((weak))

IOS6_WEAK int SDL_SYS_JoystickInit(void) { return 0; }
IOS6_WEAK int SDL_SYS_NumJoysticks(void) { return 0; }
IOS6_WEAK void SDL_SYS_JoystickDetect(void) {}
IOS6_WEAK const char *SDL_SYS_JoystickNameForDeviceIndex(int device_index) { (void)device_index; return NULL; }
IOS6_WEAK SDL_JoystickID SDL_SYS_GetInstanceIdOfDeviceIndex(int device_index) { (void)device_index; return -1; }
IOS6_WEAK int SDL_SYS_JoystickOpen(SDL_Joystick *joystick, int device_index) { (void)joystick; (void)device_index; return -1; }
IOS6_WEAK void SDL_SYS_JoystickUpdate(SDL_Joystick *joystick) { (void)joystick; }
IOS6_WEAK void SDL_SYS_JoystickClose(SDL_Joystick *joystick) { (void)joystick; }
IOS6_WEAK void SDL_SYS_JoystickQuit(void) {}
IOS6_WEAK SDL_bool SDL_SYS_JoystickAttached(SDL_Joystick *joystick) { (void)joystick; return SDL_FALSE; }
IOS6_WEAK SDL_JoystickGUID SDL_SYS_JoystickGetDeviceGUID(int device_index) {
    SDL_JoystickGUID guid;
    (void)device_index;
    SDL_zero(guid);
    return guid;
}
IOS6_WEAK SDL_JoystickGUID SDL_SYS_JoystickGetGUID(SDL_Joystick *joystick) {
    SDL_JoystickGUID guid;
    (void)joystick;
    SDL_zero(guid);
    return guid;
}

IOS6_WEAK void glBlitFramebuffer(GLint srcX0, GLint srcY0, GLint srcX1, GLint srcY1,
                                 GLint dstX0, GLint dstY0, GLint dstX1, GLint dstY1,
                                 GLbitfield mask, GLenum filter) {
    (void)srcX0; (void)srcY0; (void)srcX1; (void)srcY1;
    (void)dstX0; (void)dstY0; (void)dstX1; (void)dstY1;
    (void)mask; (void)filter;
}
IOS6_WEAK void glInvalidateFramebuffer(GLenum target, GLsizei numAttachments, const GLenum *attachments) {
    (void)target; (void)numAttachments; (void)attachments;
}
IOS6_WEAK void glRenderbufferStorageMultisample(GLenum target, GLsizei samples, GLenum internalformat,
                                                GLsizei width, GLsizei height) {
    (void)target; (void)samples; (void)internalformat; (void)width; (void)height;
}
#endif

// Updates SDL2 keyboard state array, modifier state (Shift), and pushes KEYDOWN/KEYUP event.
void sdlpop_ios6_send_key(int scancode, int pressed) {
    if (!SDL_WasInit(SDL_INIT_VIDEO)) {
        return;
    }
    if (scancode <= SDL_SCANCODE_UNKNOWN || scancode >= SDL_NUM_SCANCODES) {
        return;
    }
    SDL_SendKeyboardKey(pressed ? SDL_PRESSED : SDL_RELEASED, (SDL_Scancode)scancode);
}

int sdlpop_ios6_entry(int argc, char *argv[], int control_mode) {
    (void)control_mode;
    SDL_SetMainReady();
    SDL_SetHint(SDL_HINT_ORIENTATIONS, "LandscapeLeft LandscapeRight");

    return sdlpop_upstream_main(argc, argv);
}
