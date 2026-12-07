#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# SPDX-FileCopyrightText: Halo Business

# Reproducible one-shot macOS ARM64 build orchestrator for Halo Office.
# All intermediate caches, build directories, DerivedData, and final outputs
# live under an external .halo-build/ directory so `git status` stays clean.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
HALO_BUILD_DIR="${HALO_BUILD_DIR:-$(cd "${REPO_ROOT}/.." && pwd)/.halo-build}"

SKIP_COMMON=0
SKIP_SDK=0
SKIP_DMG=0
DOCKER_BUILDER="${DOCKER_BUILDER:-}"
COMPANY_NAME="${COMPANY_NAME:-Halo Business}"
PRODUCT_NAME="${PRODUCT_NAME:-Halo Office}"
PACKAGE_NAME="${PACKAGE_NAME:-Halo-Office}"
BUNDLE_ID="${BUNDLE_ID:-com.halobusiness.halo-office}"
THEME="${THEME:-halo-office}"
if [ -z "${PRODUCT_VERSION:-}" ] || [ -z "${BUILD_NUMBER:-}" ]; then
    _ver_out="$("${REPO_ROOT}/build/version.sh" --dev 1)"
    _default_product_version="$(printf '%s\n' "${_ver_out}" | sed -n 's/^product_version=//p')"
    _default_build_number="$(printf '%s\n' "${_ver_out}" | sed -n 's/^build_number=//p')"
    PRODUCT_VERSION="${PRODUCT_VERSION:-${_default_product_version}}"
    BUILD_NUMBER="${BUILD_NUMBER:-${_default_build_number}}"
fi

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Builds Halo Office for macOS ARM64 (.app and .dmg) using external build caches
under HALO_BUILD_DIR (default: <parent-of-repo>/.halo-build).

Options:
  --halo-build-dir <dir>   External build/cache root (default: ${HALO_BUILD_DIR})
  --out-dir <dir>          Output directory for .app and .dmg (default: <halo-build-dir>/out)
  --builder <name>         Docker Buildx builder name (auto-detects kiri-build if present)
  --version <ver>          Product version (default: VERSION.txt -> ${PRODUCT_VERSION})
  --build-number <num>     Build identifier (default: ${BUILD_NUMBER})
  --skip-common            Reuse existing <halo-build-dir>/common payload
  --skip-sdk               Skip desktop-apps/scripts/build.sh (reuse existing macos-stage)
  --skip-dmg               Build .app only; skip make-dmg.sh and hdiutil verify
  -h, --help               Show this help
EOF
}

CUSTOM_OUT_DIR=""
while [ $# -gt 0 ]; do
    case "$1" in
        --halo-build-dir) HALO_BUILD_DIR="$2"; shift 2 ;;
        --out-dir)        CUSTOM_OUT_DIR="$2"; shift 2 ;;
        --builder)        DOCKER_BUILDER="$2"; shift 2 ;;
        --version)        PRODUCT_VERSION="$2"; shift 2 ;;
        --build-number)   BUILD_NUMBER="$2"; shift 2 ;;
        --skip-common)    SKIP_COMMON=1; shift ;;
        --skip-sdk)       SKIP_SDK=1; shift ;;
        --skip-dmg)       SKIP_DMG=1; shift ;;
        -h|--help)        usage; exit 0 ;;
        *)                echo "error: unknown argument: $1" 1>&2; usage 1>&2; exit 1 ;;
    esac
done

case "${BUILD_NUMBER}" in
    0)   DISPLAY_VERSION="${PRODUCT_VERSION}" ;;
    0~*) DISPLAY_VERSION="${PRODUCT_VERSION}-${BUILD_NUMBER#0~}" ;;
    *)   DISPLAY_VERSION="${PRODUCT_VERSION}-${BUILD_NUMBER}" ;;
esac

mkdir -p "${HALO_BUILD_DIR}"
HALO_BUILD_DIR="$(cd "${HALO_BUILD_DIR}" && pwd)"

export VCPKG_ROOT="${VCPKG_ROOT:-${HALO_BUILD_DIR}/vcpkg}"
export EO_3RDPARTY="${EO_3RDPARTY:-${HALO_BUILD_DIR}/halo-3rdparty}"
SDK_BUILD_DIR="${SDK_BUILD_DIR:-${HALO_BUILD_DIR}/build-mac-sdk}"
STAGE_DIR="${STAGE_DIR:-${HALO_BUILD_DIR}/macos-stage}"
COMMON_DIR="${COMMON_DIR:-${HALO_BUILD_DIR}/common}"
DERIVED_DATA_DIR="${DERIVED_DATA_DIR:-${HALO_BUILD_DIR}/DerivedData}"
OUT_DIR="${CUSTOM_OUT_DIR:-${OUT_DIR:-${HALO_BUILD_DIR}/out}}"

export CCACHE_DIR="${CCACHE_DIR:-${HALO_BUILD_DIR}/ccache}"
export CCACHE_MAXSIZE="${CCACHE_MAXSIZE:-10G}"
export NONINTERACTIVE=1
export GIT_TERMINAL_PROMPT=0
export BUILDX_BAKE_ENTITLEMENTS_FS=0

CPU_COUNT="$(sysctl -n hw.ncpu 2>/dev/null || echo 8)"
export VCPKG_MAX_CONCURRENCY="${VCPKG_MAX_CONCURRENCY:-${CPU_COUNT}}"
export CMAKE_BUILD_PARALLEL_LEVEL="${CMAKE_BUILD_PARALLEL_LEVEL:-${CPU_COUNT}}"

for extra_bin in "${HOME}/.kiri/bin" "/opt/homebrew/bin"; do
    if [ -d "${extra_bin}" ] && [[ ":${PATH}:" != *":${extra_bin}:"* ]]; then
        export PATH="${extra_bin}:${PATH}"
    fi
done

if [ -z "${CORE_PYTHON:-}" ]; then
    if [ -x "/opt/homebrew/bin/python3.11" ]; then
        export CORE_PYTHON="/opt/homebrew/bin/python3.11"
    else
        export CORE_PYTHON="$(command -v python3)"
    fi
fi

mkdir -p "${CCACHE_DIR}" "${DERIVED_DATA_DIR}" "${OUT_DIR}"

if [ "${SKIP_COMMON}" -eq 0 ]; then
    echo "==> [1/7] Fetching core WASM and building desktop-common payload"
    "${REPO_ROOT}/build/fetch-core-wasm.sh"

    BUILD_DATE="$(date -u +%F)"
    BUILD_COMMITS="DesktopEditors=$(git -C "${REPO_ROOT}" rev-parse HEAD) $(git -C "${REPO_ROOT}" submodule foreach --quiet 'echo $name=$(git rev-parse HEAD)' | tr '\n' ' ')"
    BUILD_COMMITS="${BUILD_COMMITS% }"

    if [ -z "${DOCKER_BUILDER}" ] && docker buildx inspect kiri-build >/dev/null 2>&1; then
        DOCKER_BUILDER="kiri-build"
    fi

    mkdir -p "${REPO_ROOT}/build/deploy"
    bake_args=(--allow=fs.read=.. -f ./docker-bake.hcl desktop-common --set '*.context=..' --set desktop-common.output=type=tar,dest=./deploy/common.tar)
    if [ -n "${DOCKER_BUILDER}" ]; then
        bake_args=(--builder "${DOCKER_BUILDER}" "${bake_args[@]}")
    fi

    CORE_WASM_ARG=""
    if [ -d "${REPO_ROOT}/build/core-wasm-package" ]; then
        CORE_WASM_ARG="./core-wasm-package"
    fi

    (
        cd "${REPO_ROOT}/build"
        CORE_WASM_PACKAGE="${CORE_WASM_ARG}" \
        PRODUCT_VERSION="${PRODUCT_VERSION}" \
        BUILD_NUMBER="${BUILD_NUMBER}" \
        COMPANY_NAME="${COMPANY_NAME}" \
        PRODUCT_NAME="${PRODUCT_NAME}" \
        THEME="${THEME}" \
        BUILD_DATE="${BUILD_DATE}" \
        BUILD_COMMITS="${BUILD_COMMITS}" \
        docker buildx bake "${bake_args[@]}"
    )

    rm -rf "${COMMON_DIR}"
    mkdir -p "${COMMON_DIR}"
    tar -xf "${REPO_ROOT}/build/deploy/common.tar" -C "${COMMON_DIR}"
else
    echo "==> [1/7] Skipping desktop-common build (--skip-common); using ${COMMON_DIR}"
fi

if [ ! -e "${COMMON_DIR}/index.html" ] || [ ! -d "${COMMON_DIR}/editors" ]; then
    echo "error: common payload missing at ${COMMON_DIR}" 1>&2
    exit 1
fi

if [ "${SKIP_SDK}" -eq 0 ]; then
    echo "==> [2/7] Building native dependencies, core, and desktop-sdk"
    if [ ! -x "${VCPKG_ROOT}/vcpkg" ]; then
        if [ ! -d "${VCPKG_ROOT}" ]; then
            git clone --filter=blob:none https://github.com/microsoft/vcpkg.git "${VCPKG_ROOT}"
        fi
        "${VCPKG_ROOT}/bootstrap-vcpkg.sh" -disableMetrics
    fi

    (
        cd "${REPO_ROOT}"
        PRODUCT_VERSION="${PRODUCT_VERSION}" ./desktop-apps/scripts/build.sh \
            --build-dir "${SDK_BUILD_DIR}" \
            --third-party-dir "${EO_3RDPARTY}" \
            --ccache \
            -- -DEO_CORE_OUTPUT_DIR="${STAGE_DIR}/converter" -DEO_CORE_TOOLS_DIR="${STAGE_DIR}/converter"
    )
else
    echo "==> [2/7] Skipping desktop-sdk build (--skip-sdk); using ${STAGE_DIR}"
fi

echo "==> [3/7] Staging web payload, fonts, and theme thumbnails"
"${SCRIPT_DIR}/stage.sh" \
    --stage-dir "${STAGE_DIR}" \
    --payload-dir "${COMMON_DIR}"

echo "==> [4/7] Regenerating branding assets and patching Info.plist"
"${REPO_ROOT}/desktop-apps/macos/regenerate-branding-assets.sh"
"${REPO_ROOT}/desktop-apps/macos/apply-branding.sh" \
    --company-name "${COMPANY_NAME}" \
    --product-name "${PRODUCT_NAME}" \
    --version "${PRODUCT_VERSION}" \
    --bundle-version "${DISPLAY_VERSION}"

APP_PATH="${OUT_DIR}/${PRODUCT_NAME}.app"
echo "==> [5/7] Building ${PRODUCT_NAME}.app with xcodebuild"
# Remove any prior .app bundle so Xcode's CpResource always copies fresh
# login/providers/editors/converter resources after Copy Library updates
# Vendor/Euro-Office, while preserving compiled objects in DERIVED_DATA_DIR.
rm -rf "${APP_PATH}"
xcodebuild \
    -project "${REPO_ROOT}/desktop-apps/macos/Euro-Office.xcodeproj" \
    -scheme "Euro-Office-arm" \
    -configuration Release \
    -derivedDataPath "${DERIVED_DATA_DIR}" \
    EO_MAC_STAGE_DIR="${STAGE_DIR}" \
    CONFIGURATION_BUILD_DIR="${OUT_DIR}" \
    PRODUCT_NAME="${PRODUCT_NAME}" \
    PRODUCT_BUNDLE_IDENTIFIER="${BUNDLE_ID}" \
    build

if [ ! -d "${APP_PATH}" ]; then
    echo "error: expected app bundle not found at ${APP_PATH}" 1>&2
    exit 1
fi

echo "==> [6/7] Cleaning case-insensitive collisions and verifying ad-hoc signature"
# On case-sensitive APFS, an empty Contents/Resources/license directory collides
# with Contents/Resources/LICENSE when copying onto a case-insensitive DMG volume.
if [ -d "${APP_PATH}/Contents/Resources/license" ] && [ -z "$(ls -A "${APP_PATH}/Contents/Resources/license")" ]; then
    rmdir "${APP_PATH}/Contents/Resources/license"
fi

if ! codesign --verify --deep --strict "${APP_PATH}" 2>/dev/null; then
    codesign --force --sign - --options runtime --preserve-metadata=entitlements "${APP_PATH}"
    codesign --verify --deep --strict "${APP_PATH}"
fi

if [ "${SKIP_DMG}" -eq 0 ]; then
    echo "==> [7/7] Packaging and verifying DMG"
    DMG_PATH="${OUT_DIR}/${PACKAGE_NAME}-${DISPLAY_VERSION}-macos-arm64.dmg"
    "${SCRIPT_DIR}/make-dmg.sh" \
        --app "${APP_PATH}" \
        --output "${DMG_PATH}" \
        --title "${PRODUCT_NAME}"
    hdiutil verify "${DMG_PATH}"
    echo "Build complete:"
    echo "  App: ${APP_PATH}"
    echo "  DMG: ${DMG_PATH}"
else
    echo "==> [7/7] Skipping DMG packaging (--skip-dmg)"
    echo "Build complete:"
    echo "  App: ${APP_PATH}"
fi
