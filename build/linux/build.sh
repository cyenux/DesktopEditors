#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-only
# SPDX-FileCopyrightText: Euro-Office contributors
# SPDX-FileCopyrightText: Halo Business

set -euo pipefail

usage() {
    cat <<EOF
Usage: $(basename "$0") [--no-package]

    --no-package  Build only the app and unpack it to ./deploy/desktopeditors
                  (skips the .deb/.rpm/.tar.xz packaging step).
EOF
}

TARGET="packages"
for arg in "$@"; do
    case "$arg" in
        --no-package) TARGET="desktop-app" ;;
        -h|--help)    usage; exit 0 ;;
        *)            echo "Unknown option: $arg" >&2; usage >&2; exit 1 ;;
    esac
done

REGISTRY="${REGISTRY:-ghcr.io/halo-business}"
TAG="${TAG:-latest}"
if [ -z "${PRODUCT_VERSION:-}" ] || [ -z "${BUILD_NUMBER:-}" ]; then
    _ver_out="$(../version.sh --dev 0)"
    _default_product_version="$(printf '%s\n' "${_ver_out}" | sed -n 's/^product_version=//p')"
    _default_build_number="$(printf '%s\n' "${_ver_out}" | sed -n 's/^build_number=//p')"
    PRODUCT_VERSION="${PRODUCT_VERSION:-${_default_product_version}}"
    BUILD_NUMBER="${BUILD_NUMBER:-${_default_build_number}}"
fi
BRANDING_DIR="../"
COMPANY_NAME="${COMPANY_NAME:-Halo Business}"
PRODUCT_NAME="${PRODUCT_NAME:-Halo Office}"
PUBLISHER_NAME="${PUBLISHER_NAME:-Halo Business}"
PUBLISHER_URL="${PUBLISHER_URL:-}"
THEME="${THEME:-halo-office}"
BUILD_COMMITS="DesktopEditors=$(git rev-parse HEAD) $(git -C ../.. submodule foreach --quiet 'echo $name=$(git rev-parse HEAD)' | tr '\n' ' ')"
BUILD_DATE=$(date -u +%F)

export REGISTRY TAG PRODUCT_VERSION \
       BUILD_NUMBER BRANDING_DIR COMPANY_NAME PRODUCT_NAME \
       PUBLISHER_NAME PUBLISHER_URL THEME BUILD_COMMITS BUILD_DATE

./fetch-core.sh
../fetch-core-wasm.sh
if [ -d ../core-wasm-package ]; then
    export CORE_WASM_PACKAGE=../core-wasm-package
fi

docker buildx bake -f ../docker-bake.hcl -f docker-bake.hcl "$TARGET" \
       --set "desktop-linux.contexts.desktop-common=target:desktop-common" \
       --set "*.context=../.."

if [ "$TARGET" = "desktop-app" ]; then
    rm -rf ./deploy/desktopeditors
    mkdir -p ./deploy/desktopeditors
    tar -xf ./deploy/desktopeditors.tar -C ./deploy/desktopeditors
    rm ./deploy/desktopeditors.tar
    echo "App ready: run ./start_desktop.sh from $(pwd)/deploy/desktopeditors"
fi
