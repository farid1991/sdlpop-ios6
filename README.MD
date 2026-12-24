# SDLPoP for iOS 6 (32-bit) — Theos Port

A 32-bit iOS port of [SDLPoP](https://github.com/NagyD/SDLPoP), the open-source
port of *Prince of Persia*, with a native Objective-C UIKit launcher and an
automated Theos build script.

This repository contains the iOS 6 integration layer, build configuration,
compatibility patch, and packaging script. The upstream SDLPoP C source and
game data are fetched from NagyD/SDLPoP by the build script; they are not
vendored in this repository.

## Features

- Native UIKit launcher for configuring and starting SDLPoP.
- Mod selection from the writable application data directory.
- Settings for display and audio options through `SDLPoP.ini`.
- Launcher options for `megahit`, start level, `mute`, `playdemo`, `draw`,
  `record`, and additional command-line parameters.
- On first launch, copies the bundled game data, mods, and configuration into
  `/var/mobile/Documents/SDLPoP/` so save files, mods, and replays can be kept
  in a writable location.
- On-screen touch controls implemented with UIKit/CoreGraphics.
- iPhone 5 / iPod touch 5G 4-inch launch images and legacy iOS app icons.
- Builds for both `armv7` and `armv7s` into a single Debian package when the
  available toolchain supports universal archive creation.

## Target

| Setting | Value |
| --- | --- |
| Package | `com.nagyd.sdlpop.ios6` |
| Application | `SDLPoP` |
| Architectures | `armv7 armv7s` |
| SDK | iPhoneOS 6.1 SDK |
| Minimum iOS version | iOS 6.0 |
| Build system | Theos |
| SDL | SDL 2.0.5 |
| SDL_image | SDL_image 2.0.1 |
| Package format | Debian (`.deb`) |

The intended devices are 32-bit iOS devices capable of running iOS 6, including
iPhone 3GS, iPhone 4/4S/5, iPad 2/3/4, and iPod touch 4G/5G. Actual compatibility
can vary by device, firmware, and the availability of the required frameworks.

## Repository layout

```text
.
├── ios_launcher/             # UIKit launcher, SDL bridge, touch overlay
├── patches/                  # Upstream iOS 6 compatibility patch
├── Resources/                # Info.plist, SDLPoP.ini, app/launch images
├── scripts/
│   └── build_theos_ios6.sh   # Downloads/builds dependencies and packages app
├── Makefile                  # Theos application target
├── control                   # Debian package metadata
├── entitlements.plist        # Application entitlements
├── .gitignore
├── LICENSE                   # GNU GPL version 3
└── README.MD
```

The build script creates additional working directories and generated files,
including `upstream_sdlpop/`, `sdlpop_src/`, `sdlpop_assets/`, `deps/`, and
`sdlpop_sources.mk`. These are build outputs and are intentionally ignored by
Git.

## Requirements

The build host needs:

- Theos, with its iOS toolchain installed.
- An iPhoneOS 6.1 SDK available to Theos (normally under `$THEOS/sdks/`).
- `bash`, `make`, `git`, `curl`, `tar`, and `python3`.
- Theos-compatible ARM archiver tools (`ar` / `ranlib`); `lipo` or `llvm-lipo`
  is used when available to combine the per-architecture SDL static libraries.
- Network access to clone SDLPoP and download SDL source archives on the first
  build.

This project does **not** install Theos or the iOS SDK. It detects an existing
installation and stops with an error if the required toolchain or SDK cannot
be found.

## Build

Clone this repository, make the build script executable, and run it:

```sh
git clone https://github.com/<your-account>/SDLPoP-iOS6-Theos.git
cd SDLPoP-iOS6-Theos
chmod +x scripts/build_theos_ios6.sh

# Optional: set these if your installation is not in a detected location.
export THEOS="$HOME/theos"
# export SDK_PATH="$THEOS/sdks/iPhoneOS6.1.sdk"

./scripts/build_theos_ios6.sh
```

The script will:

1. Detect Theos and the iPhoneOS 6.1 SDK.
2. Clone the upstream SDLPoP repository if it is not already present.
3. Copy the upstream C sources and game assets into generated working
   directories, then adapt the upstream entry point for the UIKit launcher.
4. Build SDL 2.0.5 and SDL_image 2.0.1 for the legacy iOS target, applying
   compatibility adjustments for the iPhoneOS 6.1 SDK.
5. Build the application with Theos and create a Debian package.

The resulting package is placed in `packages/`.

### SDK and Theos detection overrides

The script checks `$THEOS` and common Theos installation paths. To use a
non-standard SDK location, set `SDK_PATH` to the SDK directory before running
the script. The SDK must be the iPhoneOS 6.1 SDK expected by this project.

## Install

On a jailbroken iOS 6 device, copy the generated `.deb` to the device and
install it with `dpkg`:

```sh
scp packages/*.deb root@<DEVICE_IP>:/tmp/
ssh root@<DEVICE_IP> 'dpkg -i /tmp/<PACKAGE_FILE>.deb && uicache'
```

Replace `<DEVICE_IP>` and `<PACKAGE_FILE>` with the device address and actual
package filename. Restart SpringBoard if the application icon does not appear.

## Runtime data

The launcher initializes the writable directory at:

```text
/var/mobile/Documents/SDLPoP/
```

The bundled `data/`, `mods/` (when present), and `SDLPoP.ini` are copied there
on first run. Savegames and user-created content are stored in this writable
location rather than the read-only application bundle.

## Credits and licenses

- **SDLPoP:** David Nagy (`NagyD`) and the SDLPoP contributors. Upstream:
  <https://github.com/NagyD/SDLPoP>
- **SDL:** Simple DirectMedia Layer team. <https://www.libsdl.org/>
- **SDL_image:** SDL_image contributors. <https://github.com/libsdl-org/SDL_image>
- **iOS 6 port and launcher integration:** contributors to this repository.

SDLPoP is distributed under the GNU General Public License, version 3
(GPL-3.0-only), matching the upstream project. See [`LICENSE`](LICENSE) for the
full license text. SDL and SDL_image retain their respective upstream license
terms; consult the license files included with their source distributions.

### AI assistance disclaimer

This project was developed with assistance from AI tools, including:

- ChatGPT by OpenAI
- Claude by Anthropic
- Gemini by Google

AI tools were used to assist with code development, debugging, compatibility
fixes, build configuration, and documentation. All generated or suggested
changes are subject to human review, testing, and verification. AI assistance
does not imply endorsement by OpenAI or Anthropic.

## Disclaimer

This project is an unofficial community port. It is not affiliated with,
endorsed by, or sponsored by the original *Prince of Persia* rights holders,
Apple, or the SDL project. The game itself and any required original game data
may be subject to separate copyright and licensing terms; this repository
does not provide proprietary game assets.
