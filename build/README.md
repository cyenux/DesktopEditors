# Building Halo Office Desktop Editors

This directory holds everything needed to build **Halo Office** (Halo Business, based on Euro-Office Desktop Editors and the original ONLYOFFICE DesktopEditors) from source on Linux, Windows, and macOS.

If you just want to build, go straight to your platform:

- **[Linux](./linux/README.md)** — a Docker-based build (`docker buildx bake`)
- **[Windows](./windows/README.md)** — a PowerShell-driven MSVC build (`build.ps1`)
- **[macOS](./macos/README.md)** — a one-shot macOS ARM64 build (`build/macos/build.sh`, native CMake + Xcode)

The rest of this page explains the model all platforms share.

## Prerequisites (all platforms)

This is a *super-repository*: the component source code lives in submodules (`core`, `core-fonts`, `desktop-apps`, `desktop-sdk`, `dictionaries`, `document-templates`, `sdkjs`, `sdkjs-forms`, `web-apps`). You **must** check them out before building:

```sh
git submodule update --init --recursive
```

Every command in these guides assumes you are running from the **repository root** (the directory that contains this `build/` folder), not from inside `build/` itself.

## The big picture: common payload + platform builds

A full release combines a platform-independent web/WASM payload with native builds for Windows, Linux, and macOS:

| Job             | Runs on          | Produces                                                                       |
| --------------- | ---------------- | ------------------------------------------------------------------------------ |
| `build-common`  | Linux / Docker   | the JS + WASM **editors web payload** ("common"), published as `common-files`  |
| `build-linux`   | Linux / Docker   | the desktop app + Linux packages (`.deb`, `.rpm`, `.tar.xz`)                   |
| `build-windows` | Windows / MSVC   | the desktop app + ZIP and Inno installer (optionally an MSI)                   |
| `build-macos`   | macOS / Xcode    | the desktop app (`Halo Office.app`) + DMG installer                            |

> **All desktop builds consume the output of `build-common`.**

`build-common` compiles the web editors (HTML/JS) and the core WASM once, on Linux, because that part is platform-independent. The native desktop builds then overlay that payload onto the native application they compile.

## Build *definition* vs. build *orchestration*

The build is split into two layers:

- **The build definition** — *what* to compile and how to link it — lives in **`desktop-apps/win-linux/CMakeLists.txt`** (and `desktop-sdk/ChromiumBasedEditors/lib` + `desktop-apps/macos/` on macOS). It is configured and built by **`desktop-apps/scripts/build.sh`** (Linux, macOS) and **`build/windows/build.ps1`** (Windows), which link `core` as a prebuilt package from the build cache or build `core` first when needed (`core/scripts/core_package.py`). The editors' WebAssembly modules come from `build/fetch-core-wasm.sh` (bake variable `CORE_WASM_PACKAGE`).
- **The orchestration** — provision a toolchain, fetch dependencies, invoke CMake/Xcode, run post-build steps, package — is **per-platform**:
  - Linux: Dockerfiles driven by `docker-bake.hcl` (see [linux/](./linux/README.md))
  - Windows: `windows/build.ps1` (see [windows/](./windows/README.md))
  - macOS: `macos/build.sh` and `macos/stage.sh` / `macos/make-dmg.sh` (see [macos/](./macos/README.md))

## Shared concepts

### Dependencies via vcpkg (manifest mode)

Native third-party libraries are resolved by **vcpkg in manifest mode**. The manifest and its version pins live in **`core/vcpkg.json`** (`VCPKG_MANIFEST_DIR` points CMake at `core`).

### Compiler caching + the Ninja generator

Builds use **ccache** (Linux/macOS) or **sccache** (Windows) via `CMAKE_C_COMPILER_LAUNCHER` / `CMAKE_CXX_COMPILER_LAUNCHER` with the **Ninja** generator.

### Versioning and branding

In CI, `PRODUCT_VERSION` and `BUILD_NUMBER` come from the tag (`v9.3.6` → `9.3.6` / `0`, `v9.3.6-rc.1` → `9.3.6` / `0~rc.1`), otherwise from `VERSION.txt` and `dev.1`. Defaults:

| Variable                                  | Meaning                            | Default          |
| ----------------------------------------- | ---------------------------------- | ---------------- |
| `PRODUCT_VERSION`                         | marketing version                  | `VERSION.txt`    |
| `BUILD_NUMBER`                            | build identifier                   | `dev.1`          |
| `COMPANY_NAME` / `PUBLISHER_NAME`         | company / package vendor           | `Halo Business`  |
| `PRODUCT_NAME`                            | application name                   | `Halo Office`    |
| `THEME`                                   | web-apps / desktop-js theme        | `halo-office`    |
| `REGISTRY`                                | container registry for bake cache  | `ghcr.io/halo-business` |

In-app auto-updaters (Sparkle / WinSparkle) are disabled by default.

## Where to go next

- Building on **[Linux](./linux/README.md)**
- Building on **[Windows](./windows/README.md)**
- Building on **[macOS](./macos/README.md)**
