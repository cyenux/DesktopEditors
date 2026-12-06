# Building on macOS

Building Halo Office for macOS ARM64 can be done in one command with **`build/macos/build.sh`**, or step by step using `desktop-apps/scripts/build.sh`, `build/macos/stage.sh`, `xcodebuild`, and `build/macos/make-dmg.sh`.

> New here? Read the **[build overview](../README.md)** first — it explains the common payload, vcpkg, and caching.

## Prerequisites

- Xcode with the `Euro-Office-arm` scheme (`desktop-apps/macos/Euro-Office.xcodeproj`).
- **CMake**, **Ninja**, and **vcpkg** (bootstrapped, or auto-bootstrapped by `build/macos/build.sh`).
- Homebrew `autoconf`, `automake`, GNU `libtool` (not Apple's `/usr/bin/libtool`), `pkg-config`, `ccache`, `jq`, and Node.js (`npx` for `appdmg`).
- The submodules checked out (`git submodule update --init --recursive`), including `core-fonts`.
- Docker (or Kiri / Buildx) for building the `desktop-common` web payload with `type=tar` (avoid `type=local` on macOS virtiofs, which can stall on many small files).

## Quick start (one-shot build)

Run from the **repository root**:

```bash
./build/macos/build.sh
```

`build.sh` keeps all intermediate caches and outputs outside the git working tree under `../.halo-build/` (`HALO_BUILD_DIR`), so `git status` stays clean:

- `../.halo-build/vcpkg` — bootstrapped vcpkg
- `../.halo-build/halo-3rdparty` — prebuilt/built 3rd-party dependencies (`EO_3RDPARTY`)
- `../.halo-build/build-mac-sdk` — CMake build directory for `core` and `desktop-sdk`
- `../.halo-build/macos-stage` — staged frameworks, `converter/`, `editors/`, `fonts/`, `providers/`
- `../.halo-build/ccache` — ccache directory (`10G` max)
- `../.halo-build/DerivedData` — Xcode DerivedData
- `../.halo-build/common` — extracted `desktop-common` payload
- `../.halo-build/out` — final `Halo Office.app` and `Halo-Office-<version>-<build>-macos-arm64.dmg`

Useful flags:

- `--skip-common` — reuse existing `../.halo-build/common`
- `--skip-sdk` — reuse existing `../.halo-build/macos-stage` native binaries
- `--skip-dmg` — build `Halo Office.app` only without creating the DMG
- `--builder <name>` — specify the `docker buildx` builder (auto-detects `kiri-build` if present)

## Manual steps

Set these once and reuse them across all steps:

```bash
REPO=/path/to/DesktopEditors
HALO_BUILD="$(dirname "${REPO}")/.halo-build"
VCPKG="${HALO_BUILD}/vcpkg"
EO_3RDPARTY="${HALO_BUILD}/halo-3rdparty"
STAGE="${HALO_BUILD}/macos-stage"
OUT="${HALO_BUILD}/out"
```

1. **Build the common payload**:
   ```bash
   ./build/fetch-core-wasm.sh
   cd build
   CORE_WASM_PACKAGE=./core-wasm-package \
   COMPANY_NAME="Halo Business" PRODUCT_NAME="Halo Office" THEME="halo-office" \
   docker buildx bake --allow=fs.read=.. -f ./docker-bake.hcl desktop-common \
     --set '*.context=..' \
     --set desktop-common.output=type=tar,dest=./deploy/common.tar
   cd ..
   mkdir -p "${HALO_BUILD}/common"
   tar -xf build/deploy/common.tar -C "${HALO_BUILD}/common"
   ```

2. **Build `desktop-sdk`** against `core`:
   ```bash
   VCPKG_ROOT="${VCPKG}" "${REPO}/desktop-apps/scripts/build.sh" \
     --build-dir "${HALO_BUILD}/build-mac-sdk" \
     --third-party-dir "${EO_3RDPARTY}" \
     --ccache \
     -- -DEO_CORE_OUTPUT_DIR="${STAGE}/converter" -DEO_CORE_TOOLS_DIR="${STAGE}/converter"
   ```

3. **Stage web payload, fonts, and theme thumbnails**:
   ```bash
   "${REPO}/build/macos/stage.sh" \
     --stage-dir "${STAGE}" \
     --payload-dir "${HALO_BUILD}/common"
   ```

4. **Apply branding/version**:
   ```bash
   "${REPO}/desktop-apps/macos/regenerate-branding-assets.sh"
   "${REPO}/desktop-apps/macos/apply-branding.sh" \
     --company-name "Halo Business" \
     --product-name "Halo Office" \
     --version "$(cat "${REPO}/VERSION.txt")"
   ```

5. **Build the Xcode project**:
   ```bash
   xcodebuild -project "${REPO}/desktop-apps/macos/Euro-Office.xcodeproj" \
     -scheme Euro-Office-arm -configuration Release \
     -derivedDataPath "${HALO_BUILD}/DerivedData" \
     EO_MAC_STAGE_DIR="${STAGE}" \
     CONFIGURATION_BUILD_DIR="${OUT}" \
     PRODUCT_NAME="Halo Office" \
     PRODUCT_BUNDLE_IDENTIFIER="com.halobusiness.halo-office" \
     build
   ```

6. **Clean case-sensitive FS collision & verify signature**:
   On a case-sensitive APFS source volume, an empty `Contents/Resources/license` directory collides with `Contents/Resources/LICENSE` when copying into a case-insensitive DMG image:
   ```bash
   rmdir "${OUT}/Halo Office.app/Contents/Resources/license" 2>/dev/null || true
   codesign --verify --deep --strict "${OUT}/Halo Office.app"
   ```

7. **Package and verify the DMG**:
   ```bash
   DMG_PATH="${OUT}/Halo-Office-$(cat "${REPO}/VERSION.txt")-dev.1-macos-arm64.dmg"
   "${REPO}/build/macos/make-dmg.sh" \
     --app "${OUT}/Halo Office.app" \
     --output "${DMG_PATH}" \
     --title "Halo Office"
   hdiutil verify "${DMG_PATH}"
   ```

## What `stage.sh` does

In order: restore cached generator binaries if needed → verify `x2t`, `allfontsgen`, `allthemesgen` and the web payload → merge `index.html`, `editors/`, `fonts/`, `providers/`, `LICENSE`, `LICENSE-CC.txt`, `3DPARTYLICENSE`, `NOTICE`, `MODIFICATIONS.txt`, and `converter/` → run `allfontsgen` (native + web `AllFonts.js`, `font_selection.bin`, verified by size) → run `allthemesgen` (slide-theme thumbnails) → move generator binaries out of `converter/` into `stage-generators/` so they do not ship.
