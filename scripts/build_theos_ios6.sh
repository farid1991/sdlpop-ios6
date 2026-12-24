#!/usr/bin/env bash
set -euo pipefail

# Automated SDLPoP iOS 6 (32-bit) + Theos Builder Script
# Target: armv7 armv7s | iPhoneOS 6.1 SDK | Min iOS 6.0

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
UPSTREAM_REPO="https://github.com/NagyD/SDLPoP.git"
SDL2_VERSION="2.0.5"       # Enables SDL_RenderSetIntegerScale for SDLPoP (patched below for iPhoneOS6.1.sdk)
SDL2_IMG_VERSION="2.0.1"
DEPS_STAMP="deps/ios6/.built_version"
EXPECTED_STAMP="${SDL2_VERSION}_${SDL2_IMG_VERSION}_armv7 armv7s"

echo "==> Detecting Theos toolchain..."
detect_theos() {
  if [ -n "${THEOS:-}" ] && [ -f "${THEOS}/makefiles/common.mk" ]; then
    echo "${THEOS}"
    return 0
  fi
  for candidate in \
    "${HOME}/theos" \
    "/opt/theos" \
    "/usr/local/theos" \
    "/var/theos" \
    "/private/var/theos"; do
    if [ -f "${candidate}/makefiles/common.mk" ]; then
      echo "${candidate}"
      return 0
    fi
  done
  return 1
}

if ! THEOS="$(detect_theos)"; then
  echo "ERROR: Theos installation not found."
  echo "Checked: $THEOS, $HOME/theos, /opt/theos, /usr/local/theos, /var/theos"
  echo "Install Theos and run: export THEOS=/path/to/theos"
  exit 1
fi
export THEOS
echo "    Found Theos: ${THEOS}"

echo "==> Detecting iPhoneOS 6.1 SDK (and 6.1)..."
detect_sdk() {
  # 1. Explicit override via SDK_PATH
  if [ -n "${SDK_PATH:-}" ] && [ -d "${SDK_PATH}" ]; then
    echo "${SDK_PATH}"
    return 0
  fi

  # 2. Standard Theos & common Linux/macOS SDK locations (exact match for 6.1, then 6.1)
  local versions=("6.1")
  if [ "6.1" != "6.1" ]; then
    versions+=("6.1")
  fi

  for ver in "${versions[@]}"; do
    for candidate in \
      "${THEOS}/sdks/iPhoneOS${ver}.sdk" \
      "${THEOS}/sdks/iphoneos${ver}.sdk" \
      "${HOME}/theos/sdks/iPhoneOS${ver}.sdk" \
      "/opt/theos/sdks/iPhoneOS${ver}.sdk" \
      "/opt/sdks/iPhoneOS${ver}.sdk"; do
      if [ -d "${candidate}" ] && { [ -f "${candidate}/SDKSettings.plist" ] || [ -f "${candidate}/usr/include/stdio.h" ]; }; then
        echo "${candidate}"
        return 0
      fi
    done

    # Case-insensitive fallback scan inside $THEOS/sdks/
    if [ -d "${THEOS}/sdks" ]; then
      local found
      found="$(find "${THEOS}/sdks" -maxdepth 1 -type d -iname "iphoneos${ver}*.sdk" 2>/dev/null | head -n1 || true)"
      if [ -n "${found}" ] && { [ -f "${found}/SDKSettings.plist" ] || [ -f "${found}/usr/include/stdio.h" ]; }; then
        echo "${found}"
        return 0
      fi
    fi
  done

  # 3. macOS xcrun fallback if active Xcode provides iPhoneOS 6.1 SDK
  if command -v xcrun >/dev/null 2>&1; then
    local xc_sdk xc_ver
    xc_sdk="$(xcrun --sdk iphoneos --show-sdk-path 2>/dev/null || true)"
    xc_ver="$(xcrun --sdk iphoneos --show-sdk-version 2>/dev/null || true)"
    if [ -n "${xc_sdk}" ] && [ -d "${xc_sdk}" ] && [[ "${xc_ver}" == 6.1* || "${xc_ver}" == "6.1"* ]]; then
      echo "${xc_sdk}"
      return 0
    fi
  fi

  return 1
}

if ! SDK_PATH="$(detect_sdk)"; then
  echo "ERROR: iPhoneOS 6.1 / 6.1 SDK not found."
  if [ -d "${THEOS}/sdks" ]; then
    echo "Available SDKs in ${THEOS}/sdks:"
    ls -1 "${THEOS}/sdks" 2>/dev/null | sed 's/^/  - /' || echo "  (none)"
  else
    echo "Directory ${THEOS}/sdks does not exist."
  fi
  echo "Place iPhoneOS6.1.sdk in ${THEOS}/sdks/ (or set SDK_PATH=/path/to/iPhoneOS6.1.sdk)."
  exit 1
fi

SDK_VERSION="$(basename "${SDK_PATH}" | sed -E 's/^[iI][pP]hone[oO][sS]([0-9]+\.[0-9]+).*\.sdk$/\1/')"
export SDK_PATH
echo "    Found SDK: ${SDK_PATH} (detected version: ${SDK_VERSION:-unknown})"

if [ -d "${THEOS}/sdks" ] && [ "${SDK_PATH}" != "${THEOS}/sdks/$(basename "${SDK_PATH}")" ]; then
  echo "    NOTE: SDK is outside ${THEOS}/sdks/. Theos expects ${THEOS}/sdks/iPhoneOS${SDK_VERSION:-6.1}.sdk"
  echo "          Run: ln -s "${SDK_PATH}" "${THEOS}/sdks/iPhoneOS${SDK_VERSION:-6.1}.sdk""
fi

for req in python3 git curl tar make; do
  if ! command -v "${req}" >/dev/null 2>&1; then
    echo "ERROR: Required tool '${req}' is not installed or not in PATH."
    exit 1
  fi
done

cd "${ROOT_DIR}"

if [ ! -d "upstream_sdlpop" ]; then
  echo "==> Cloning NagyD/SDLPoP..."
  git clone --depth 1 "${UPSTREAM_REPO}" upstream_sdlpop
fi

echo "==> Syncing SDLPoP C sources & applying iOS 6 entry patch..."
rm -rf sdlpop_src sdlpop_assets
mkdir -p sdlpop_src sdlpop_assets
cp -R upstream_sdlpop/src/* sdlpop_src/
cp -R upstream_sdlpop/data sdlpop_assets/data
if [ -d "upstream_sdlpop/mods" ]; then
  cp -R upstream_sdlpop/mods sdlpop_assets/mods
fi

python3 - <<'PYEOF'
import glob, os, re

c_files = sorted(glob.glob("sdlpop_src/*.c"))
patched_main = False

# 1. Rename upstream int main(...) -> sdlpop_upstream_main(...) under IOS6_LAUNCHER
main_re = re.compile(r'(\bint\s+)main(\s*\()')
for path in c_files:
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        src = f.read()
    if main_re.search(src) and "sdlpop_upstream_main" not in src:
        new_src = main_re.sub(
            r'\n#ifdef IOS6_LAUNCHER\n\1sdlpop_upstream_main\2\n#else\n\1main\2\n#endif\n',
            src,
            count=1,
        )
        with open(path, "w", encoding="utf-8") as f:
            f.write(new_src)
        print(f"    Patched entry point in {path}")
        patched_main = True

if not patched_main:
    raise SystemExit("ERROR: Could not locate int main(...) inside sdlpop_src/*.c")

# 2. Exclude any .c files that are #included directly by another .c file (e.g. stb_vorbis.c)
included_c = set()
inc_re = re.compile(r'#\s*include\s*"([^"]+\.c)"')
for path in c_files:
    with open(path, "r", encoding="utf-8", errors="replace") as f:
        for m in inc_re.finditer(f.read()):
            included_c.add(os.path.basename(m.group(1)))

compile_list = [p for p in c_files if os.path.basename(p) not in included_c]
with open("sdlpop_sources.mk", "w", encoding="utf-8") as f:
    f.write("SDLPOP_C_FILES := \\\n")
    for idx, p in enumerate(compile_list):
        sep = " \\" if idx < len(compile_list) - 1 else ""
        f.write(f"\t{p}{sep}\n")
print(f"    Generated sdlpop_sources.mk ({len(compile_list)} C files; excluded included: {sorted(included_c)})")
PYEOF

# Locate ar / ranlib / lipo from Theos toolchain or system
find_tool() {
  for candidate in "$@"; do
    if [ -n "${candidate}" ] && [ -x "${candidate}" ]; then
      echo "${candidate}"
      return 0
    fi
    if command -v "${candidate}" >/dev/null 2>&1; then
      command -v "${candidate}"
      return 0
    fi
  done
  return 1
}

AR_BIN="$(find_tool \
  "${THEOS}/toolchain/linux/iphone/bin/arm-apple-darwin11-ar" \
  "${THEOS}/toolchain/linux/iphone/bin/llvm-ar" \
  "arm-apple-darwin11-ar" "llvm-ar" "ar")"
RANLIB_BIN="$(find_tool \
  "${THEOS}/toolchain/linux/iphone/bin/arm-apple-darwin11-ranlib" \
  "${THEOS}/toolchain/linux/iphone/bin/llvm-ranlib" \
  "arm-apple-darwin11-ranlib" "llvm-ranlib" "ranlib")"
LIPO_BIN="$(find_tool \
  "${THEOS}/toolchain/linux/iphone/bin/lipo" \
  "${THEOS}/toolchain/linux/iphone/bin/llvm-lipo" \
  "llvm-lipo" "lipo" || true)"

NEEDS_DEPS_BUILD=0
if [ ! -f "deps/ios6/lib/libSDL2.a" ] || [ ! -f "deps/ios6/lib/libSDL2_image.a" ] || [ ! -f "deps/ios6/include/SDL2/SDL.h" ]; then
  NEEDS_DEPS_BUILD=1
elif [ ! -f "${DEPS_STAMP}" ] || [ "$(cat "${DEPS_STAMP}")" != "${EXPECTED_STAMP}" ]; then
  NEEDS_DEPS_BUILD=1
fi

if [ "${NEEDS_DEPS_BUILD}" -eq 1 ]; then
  echo "==> Preparing SDL2 ${SDL2_VERSION} & SDL2_image ${SDL2_IMG_VERSION} for iOS 6.1 (armv7 armv7s)..."
  rm -rf deps/ios6/lib deps/ios6/include/SDL2
  mkdir -p deps/src deps/ios6/lib deps/ios6/include/SDL2

  if [ ! -d "deps/src/SDL2-${SDL2_VERSION}" ]; then
    echo "    Downloading SDL2-${SDL2_VERSION}..."
    curl -fsSL "https://www.libsdl.org/release/SDL2-${SDL2_VERSION}.tar.gz" -o deps/src/sdl2.tar.gz \
      || curl -fsSL "https://github.com/libsdl-org/SDL/archive/refs/tags/release-${SDL2_VERSION}.tar.gz" -o deps/src/sdl2.tar.gz
    mkdir -p "deps/src/SDL2-${SDL2_VERSION}"
    tar -xzf deps/src/sdl2.tar.gz -C "deps/src/SDL2-${SDL2_VERSION}" --strip-components=1
  fi

  if [ ! -d "deps/src/SDL2_image-${SDL2_IMG_VERSION}" ]; then
    echo "    Downloading SDL2_image-${SDL2_IMG_VERSION}..."
    curl -fsSL "https://www.libsdl.org/projects/SDL_image/release/SDL2_image-${SDL2_IMG_VERSION}.tar.gz" -o deps/src/sdl2_img.tar.gz \
      || curl -fsSL "https://github.com/libsdl-org/SDL_image/archive/refs/tags/release-${SDL2_IMG_VERSION}.tar.gz" -o deps/src/sdl2_img.tar.gz
    mkdir -p "deps/src/SDL2_image-${SDL2_IMG_VERSION}"
    tar -xzf deps/src/sdl2_img.tar.gz -C "deps/src/SDL2_image-${SDL2_IMG_VERSION}" --strip-components=1
  fi

  # Apply iPhoneOS 6.1 SDK compatibility adjustments to SDL2 2.0.5 before copying headers
  SDK_PATH="${SDK_PATH}" SDL2_DIR="deps/src/SDL2-${SDL2_VERSION}" python3 - <<'PYEOF'
import os, re

sdk_path = os.environ["SDK_PATH"]
sdl2_dir = os.environ["SDL2_DIR"]

has_es3 = os.path.isfile(os.path.join(sdk_path, "System/Library/Frameworks/OpenGLES.framework/Headers/ES3/gl.h"))
has_gc = os.path.isdir(os.path.join(sdk_path, "System/Library/Frameworks/GameController.framework"))

cfg_path = os.path.join(sdl2_dir, "include/SDL_config_iphoneos.h")
if os.path.isfile(cfg_path):
    with open(cfg_path, "r", encoding="utf-8", errors="replace") as f:
        cfg = f.read()
    changed = False
    if not has_es3 and "SDL_VIDEO_OPENGL_ES3" in cfg:
        new_cfg = re.sub(r'#define\s+SDL_VIDEO_OPENGL_ES3\s+1', '#define SDL_VIDEO_OPENGL_ES3 0', cfg)
        if new_cfg != cfg:
            cfg = new_cfg
            changed = True
    # Ensure Metal stays disabled on iOS 6.1 SDK
    if "SDL_VIDEO_RENDER_METAL" not in cfg:
        cfg += "\n#define SDL_VIDEO_RENDER_METAL 0\n"
        changed = True
    if changed:
        with open(cfg_path, "w", encoding="utf-8") as f:
            f.write(cfg)
        print("    Patched SDL_config_iphoneos.h for iPhoneOS 6.1 SDK")

# Rewrite OpenGLES/ES3 includes -> ES2 across ALL .h/.c/.m files when SDK lacks ES3 (e.g. iPhoneOS 6.1)
if not has_es3:
    es3_map = [
        ("<OpenGLES/ES3/gl.h>", "<OpenGLES/ES2/gl.h>"),
        ("<OpenGLES/ES3/glext.h>", "<OpenGLES/ES2/glext.h>"),
    ]
    patched_files = []
    for subdir in ("include", "src"):
        base = os.path.join(sdl2_dir, subdir)
        if not os.path.isdir(base):
            continue
        for root, _, files in os.walk(base):
            for name in files:
                if not name.endswith((".h", ".c", ".m")):
                    continue
                fpath = os.path.join(root, name)
                with open(fpath, "r", encoding="utf-8", errors="replace") as f:
                    src = f.read()
                new_src = src
                for old, new in es3_map:
                    if old in new_src:
                        new_src = new_src.replace(old, new)
                if new_src != src:
                    with open(fpath, "w", encoding="utf-8") as f:
                        f.write(new_src)
                    patched_files.append(os.path.relpath(fpath, sdl2_dir))
    if patched_files:
        print(f"    Rewrote ES3->ES2 includes in {len(patched_files)} file(s): {', '.join(patched_files[:8])}" + (" ..." if len(patched_files) > 8 else ""))

    compat_path = os.path.join("deps/ios6", "ios6_sdl2_compat.h")
    with open(compat_path, "w", encoding="utf-8") as f:
        f.write("""#ifndef IOS6_SDL2_COMPAT_H
#define IOS6_SDL2_COMPAT_H

#ifdef __OBJC__
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <OpenGLES/EAGL.h>
#import <OpenGLES/EAGLDrawable.h>
#ifndef kEAGLRenderingAPIOpenGLES3
#define kEAGLRenderingAPIOpenGLES3 ((EAGLRenderingAPI)3)
#endif
#ifndef kEAGLColorFormatSRGBA8
#define kEAGLColorFormatSRGBA8 kEAGLColorFormatRGBA8
#endif
@interface UIViewController (IOS6SDL2Compat)
- (void)setNeedsStatusBarAppearanceUpdate;
@end
#endif

#ifndef GL_READ_FRAMEBUFFER_BINDING
#define GL_READ_FRAMEBUFFER_BINDING 0x8CAA
#endif
#ifndef GL_DRAW_FRAMEBUFFER_BINDING
#define GL_DRAW_FRAMEBUFFER_BINDING 0x8CA6
#endif
#ifndef GL_READ_FRAMEBUFFER
#define GL_READ_FRAMEBUFFER 0x8CA8
#endif
#ifndef GL_DRAW_FRAMEBUFFER
#define GL_DRAW_FRAMEBUFFER 0x8CA9
#endif
#ifndef GL_MAX_SAMPLES
#define GL_MAX_SAMPLES 0x8D57
#endif
#ifndef GL_RGBA8
#define GL_RGBA8 0x8058
#endif
#ifndef GL_SRGB8_ALPHA8
#define GL_SRGB8_ALPHA8 0x8C43
#endif
#ifndef GL_DEPTH24_STENCIL8
#define GL_DEPTH24_STENCIL8 0x88F0
#endif
#ifndef GL_DEPTH_COMPONENT24
#define GL_DEPTH_COMPONENT24 0x81A6
#endif
#ifndef GL_RGB565
#define GL_RGB565 0x8D62
#endif

#endif
""")
    print(f"    Wrote {compat_path}")

print(f"    SDK features: OpenGLES3={has_es3}, GameController={has_gc}")
PYEOF

  cp -R "deps/src/SDL2-${SDL2_VERSION}"/include/*.h deps/ios6/include/SDL2/
  cp "deps/src/SDL2_image-${SDL2_IMG_VERSION}/SDL_image.h" deps/ios6/include/SDL2/

  SDL2_SRC="deps/src/SDL2-${SDL2_VERSION}/src"
  SDLIMG_SRC="deps/src/SDL2_image-${SDL2_IMG_VERSION}"

  THEOS_CLANG="$(find_tool \
    "${THEOS}/toolchain/linux/iphone/bin/clang" \
    "${THEOS}/toolchain/linux/iphone/bin/arm-apple-darwin11-clang" \
    "arm-apple-darwin11-clang" "clang")"

  SDL2_LIBS_TO_LIPO=()
  SDLIMG_LIBS_TO_LIPO=()

  for ARCH in armv7 armv7s; do
    echo "==> Cross-compiling libSDL2.a & libSDL2_image.a for ${ARCH}..."
    PROBE_DIR="$(mktemp -d)"
    cat > "${PROBE_DIR}/Makefile" <<'EOF'
TARGET := iphone:clang:6.1:6.0
include $(THEOS)/makefiles/common.mk
TOOL_NAME := probe
probe_FILES := probe.c
include $(THEOS_MAKE_PATH)/tool.mk
EOF
    echo "int main(void){return 0;}" > "${PROBE_DIR}/probe.c"
    RAW_CMD="$(THEOS="${THEOS}" make -C "${PROBE_DIR}" ARCHS="${ARCH}" -n 2>/dev/null | grep -E 'clang.*probe\.c' | head -n1 || true)"
    rm -rf "${PROBE_DIR}"

    OBJ_DIR="deps/obj/${ARCH}"
    rm -rf "${OBJ_DIR}"
    mkdir -p "${OBJ_DIR}/sdl2" "${OBJ_DIR}/sdl2_image"

    RAW_CMD="${RAW_CMD}" THEOS_CLANG="${THEOS_CLANG}" SDK_PATH="${SDK_PATH}" \
    AR_BIN="${AR_BIN}" RANLIB_BIN="${RANLIB_BIN}" ARCH="${ARCH}" \
    SDL2_SRC="${SDL2_SRC}" SDLIMG_SRC="${SDLIMG_SRC}" OBJ_DIR="${OBJ_DIR}" \
    python3 - <<'PYEOF'
import glob, os, re, shlex, subprocess

raw_line = os.environ.get("RAW_CMD", "")
sdk_path = os.environ["SDK_PATH"]
arch = os.environ["ARCH"]
theos_clang = os.environ["THEOS_CLANG"]

# Extract the actual clang sub-command in case Theos chained echo and clang commands
subcmds = [s.strip().strip("()") for s in re.split(r';|&&', raw_line)]
clang_sub = next((s for s in subcmds if "clang" in s and "probe.c" in s), "")

base_cmd = []
if clang_sub:
    raw_cmd = shlex.split(clang_sub)
    skip_next = False
    for tok in raw_cmd:
        if skip_next:
            skip_next = False
            continue
        if tok in ("-o", "-MF", "-MT", "-x"):
            skip_next = True
            continue
        if tok in ("-c", "-MD", "-MMD", "-MP", "-Werror", "probe.c", "-I."):
            continue
        if tok.startswith("-I/tmp"):
            continue
        base_cmd.append(tok)

# Validate we got a genuine iOS cross-compiler invocation (never bare host x86_64 clang with -arch)
has_target = any(t == "-target" or t.startswith("--target=") for t in base_cmd)
is_darwin_clang = bool(base_cmd and ("darwin" in os.path.basename(base_cmd[0]) or "xcrun" in base_cmd[0]))
if not base_cmd or (not has_target and not is_darwin_clang):
    base_cmd = [
        theos_clang,
        "-target", f"{arch}-apple-ios6.0",
        "-isysroot", sdk_path,
    ]

print(f"    Compiler: {' '.join(base_cmd[:6])} ...")

def compile_unit(src_path, out_path, extra_flags, use_arc=False, base_cmd_override=None):
    is_objc = src_path.endswith(".m")
    if is_objc:
        lang_flags = ["-x", "objective-c", "-fobjc-arc" if use_arc else "-fno-objc-arc"]
    else:
        lang_flags = ["-x", "c", "-std=gnu99"]
    cmd_base = base_cmd_override if base_cmd_override is not None else base_cmd
    cmd = cmd_base + lang_flags + extra_flags + ["-O2", "-w", "-c", src_path, "-o", out_path]
    subprocess.run(cmd, check=True)

def strip_theos_img_overrides(cmd):
    out = []
    removed = []
    i = 0
    while i < len(cmd):
        tok = cmd[i]
        if tok in ("-I", "-isystem") and i + 1 < len(cmd):
            if "vendor/include" in cmd[i + 1]:
                removed.append(f"{tok} {cmd[i + 1]}")
                i += 2
                continue
        if tok in ("-include", "-include-pch") and i + 1 < len(cmd):
            if "Prefix.pch" in cmd[i + 1]:
                removed.append(f"{tok} {cmd[i + 1]}")
                i += 2
                continue
        if tok == "-iquote" and i + 1 < len(cmd):
            if cmd[i + 1].startswith("/tmp"):
                removed.append(f"{tok} {cmd[i + 1]}")
                i += 2
                continue
        if tok.startswith(("-I", "-isystem")) and "vendor/include" in tok:
            removed.append(tok)
            i += 1
            continue
        out.append(tok)
        i += 1
    return out, removed

sdl2_src = os.environ["SDL2_SRC"]
has_gc = os.path.isdir(os.path.join(sdk_path, "System/Library/Frameworks/GameController.framework"))

# Avoid duplicate joystick driver symbols: use iphoneos only if GameController.framework is present
joystick_dir = f"{sdl2_src}/joystick/iphoneos" if has_gc else f"{sdl2_src}/joystick/dummy"

sdl2_dirs = [
    sdl2_src,
    f"{sdl2_src}/atomic",
    f"{sdl2_src}/audio",
    f"{sdl2_src}/audio/coreaudio",
    f"{sdl2_src}/audio/dummy",
    f"{sdl2_src}/cpuinfo",
    f"{sdl2_src}/dynapi",
    f"{sdl2_src}/events",
    f"{sdl2_src}/file",
    f"{sdl2_src}/file/cocoa",
    f"{sdl2_src}/filesystem/cocoa",
    f"{sdl2_src}/haptic",
    f"{sdl2_src}/haptic/dummy",
    f"{sdl2_src}/joystick",
    joystick_dir,
    f"{sdl2_src}/loadso/dlopen",
    f"{sdl2_src}/power",
    f"{sdl2_src}/power/uikit",
    f"{sdl2_src}/render",
    f"{sdl2_src}/render/software",
    f"{sdl2_src}/render/opengles",
    f"{sdl2_src}/render/opengles2",
    f"{sdl2_src}/stdlib",
    f"{sdl2_src}/thread",
    f"{sdl2_src}/thread/pthread",
    f"{sdl2_src}/timer",
    f"{sdl2_src}/timer/unix",
    f"{sdl2_src}/video",
    f"{sdl2_src}/video/dummy",
    f"{sdl2_src}/video/uikit",
]

sdl2_units = []
for d in sdl2_dirs:
    if os.path.isdir(d):
        sdl2_units.extend(sorted(glob.glob(f"{d}/*.c")))
        sdl2_units.extend(sorted(glob.glob(f"{d}/*.m")))

# Skip files unsupported on iOS 6.1 SDK
sdl2_units = [u for u in sdl2_units if "metal" not in os.path.basename(u).lower()]

obj_dir = os.environ["OBJ_DIR"]
sdl2_flags = ["-Ideps/ios6/include/SDL2", f"-I{sdl2_src}", "-D_REENTRANT"]
if os.path.isfile("deps/ios6/ios6_sdl2_compat.h"):
    sdl2_flags.extend(["-include", "deps/ios6/ios6_sdl2_compat.h"])
sdl2_objs = []
for idx, unit in enumerate(sdl2_units):
    out_o = f"{obj_dir}/sdl2/{idx:03d}_{os.path.basename(unit)}.o"
    # SDL 2.0.5 UIKit Objective-C sources require ARC (-fobjc-arc)
    compile_unit(unit, out_o, sdl2_flags, use_arc=True)
    sdl2_objs.append(out_o)

arch = os.environ["ARCH"]
lib_sdl2 = f"deps/ios6/lib/libSDL2_{arch}.a"
subprocess.run([os.environ["AR_BIN"], "rcs", lib_sdl2] + sdl2_objs, check=True)
subprocess.run([os.environ["RANLIB_BIN"], lib_sdl2], check=True)
print(f"    Built {lib_sdl2} ({len(sdl2_objs)} units)")

# Strip Theos vendor/include and Prefix.pch so SDL2_image resolves MobileCoreServices.h from
# iPhoneOS 6.1 SDK instead of modern iOS 9-11 stub headers (and avoids Prefix.pch pulling in BackwardsCompat.h).
img_base_cmd, removed_overrides = strip_theos_img_overrides(base_cmd)
if removed_overrides:
    print(f"    Stripped {len(removed_overrides)} Theos flag(s) for SDL2_image: {', '.join(removed_overrides)}")

img_compat_path = "deps/ios6/ios6_img_compat.h"
with open(img_compat_path, "w", encoding="utf-8") as f:
    f.write(
        "#ifndef API_AVAILABLE\n"
        "#define API_AVAILABLE(...)\n"
        "#endif\n"
        "#ifndef API_DEPRECATED\n"
        "#define API_DEPRECATED(...)\n"
        "#endif\n"
    )

sdlimg_src = os.environ["SDLIMG_SRC"]
img_names = [
    "IMG.c", "IMG_bmp.c", "IMG_gif.c", "IMG_jpg.c", "IMG_lbm.c",
    "IMG_pcx.c", "IMG_png.c", "IMG_pnm.c", "IMG_tga.c", "IMG_tif.c",
    "IMG_xcf.c", "IMG_xpm.c", "IMG_xv.c", "IMG_webp.c", "IMG_ImageIO.m",
]
img_flags = [
    "-Ideps/ios6/include/SDL2",
    f"-I{sdlimg_src}",
    "-include", img_compat_path,
    "-DLOAD_PNG", "-DLOAD_JPG", "-DLOAD_BMP", "-DLOAD_GIF", "-DLOAD_TGA",
]
img_objs = []
for name in img_names:
    unit = f"{sdlimg_src}/{name}"
    if os.path.isfile(unit):
        out_o = f"{obj_dir}/sdl2_image/{name}.o"
        compile_unit(unit, out_o, img_flags, base_cmd_override=img_base_cmd)
        img_objs.append(out_o)

lib_img = f"deps/ios6/lib/libSDL2_image_{arch}.a"
subprocess.run([os.environ["AR_BIN"], "rcs", lib_img] + img_objs, check=True)
subprocess.run([os.environ["RANLIB_BIN"], lib_img], check=True)
print(f"    Built {lib_img} ({len(img_objs)} units)")
PYEOF

    SDL2_LIBS_TO_LIPO+=("deps/ios6/lib/libSDL2_${ARCH}.a")
    SDLIMG_LIBS_TO_LIPO+=("deps/ios6/lib/libSDL2_image_${ARCH}.a")
  done

  if [ "${#SDL2_LIBS_TO_LIPO[@]}" -gt 1 ] && [ -n "${LIPO_BIN}" ]; then
    "${LIPO_BIN}" -create "${SDL2_LIBS_TO_LIPO[@]}" -output deps/ios6/lib/libSDL2.a
    "${LIPO_BIN}" -create "${SDLIMG_LIBS_TO_LIPO[@]}" -output deps/ios6/lib/libSDL2_image.a
  else
    cp "${SDL2_LIBS_TO_LIPO[0]}" deps/ios6/lib/libSDL2.a
    cp "${SDLIMG_LIBS_TO_LIPO[0]}" deps/ios6/lib/libSDL2_image.a
  fi
  echo "${EXPECTED_STAMP}" > "${DEPS_STAMP}"
fi

echo "==> Building SDLPoP with Theos (deb)..."
make clean
make package FINALPACKAGE=1

echo "==> Build complete! Output located in ${ROOT_DIR}/packages/"
