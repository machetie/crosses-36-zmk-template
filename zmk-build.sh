#!/usr/bin/env bash
# Local ZMK build helper for the crosses keyboard.
#
# Usage: ./zmk-build.sh <shield> [board] [snippet] [-- <extra cmake args>]
#        ./zmk-build.sh "crosses_dongle dongle_screen" xiao_ble//zmk studio-rpc-usb-uart
#        ./zmk-build.sh --collect
#
# ZMK_WORKSPACE: west workspace holding zmk/ and zephyr/ (default: this repo).
# ZEPHYR_SDK_INSTALL_DIR: overrides the Zephyr SDK location.
# ZMK_VENV: overrides the Python venv location.

set -eo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE="$(cd "${ZMK_WORKSPACE:-$SCRIPT_DIR}" && pwd)"

collect_outputs() {
    local output_dir="$SCRIPT_DIR/firmware"
    echo "=== Collecting firmware outputs into $output_dir ==="
    rm -rf "$output_dir"
    mkdir -p "$output_dir"

    local count=0
    for uf2 in "$SCRIPT_DIR"/build/*/zephyr/zmk.uf2; do
        [ -f "$uf2" ] || continue
        local build_name
        build_name=$(basename "$(dirname "$(dirname "$uf2")")")
        local dest="$output_dir/${build_name}.uf2"
        cp "$uf2" "$dest"
        echo "  $build_name -> $dest"
        count=$((count + 1))
    done

    echo "=== Collected $count firmware file(s) ==="
}

if [ "$1" = "--collect" ]; then
    collect_outputs
    exit 0
fi

SHIELD="${1:-crosses_left}"
BOARD="${2:-nice_nano@2//zmk}"
set -- "${@:3}"

SNIPPET=""
CMAKE_EXTRA=()
if [ $# -gt 0 ]; then
    if [ "$1" = "--" ]; then
        shift
        CMAKE_EXTRA+=("$@")
    else
        SNIPPET="$1"
        shift
        if [ $# -gt 0 ] && [ "$1" = "--" ]; then
            shift
            CMAKE_EXTRA+=("$@")
        fi
    fi
fi

BUILD_DIR="$SCRIPT_DIR/build/$(echo "$SHIELD" | tr ' ' '_')_$(echo "$BOARD" | tr '/@' '__')${SNIPPET:+_$(echo "$SNIPPET" | tr '/@' '__')}"

VENV="${ZMK_VENV:-$HOME/Documents/git/zmk-workspace-venv}"

export ZEPHYR_BASE="$WORKSPACE/zephyr"
if [ -z "$ZEPHYR_SDK_INSTALL_DIR" ]; then
    ZEPHYR_SDK_INSTALL_DIR="$HOME/zephyr-sdk-0.17.0"
    [ -d "$ZEPHYR_SDK_INSTALL_DIR" ] || ZEPHYR_SDK_INSTALL_DIR=/opt/zephyr-sdk-0.16.5-1
fi
export ZEPHYR_SDK_INSTALL_DIR
export ZEPHYR_TOOLCHAIN_VARIANT=zephyr

source "$VENV/bin/activate"

# CI treats the repo as a ZMK extra module using the committed `zephyr/module.yml`.
# Pointing ZMK_EXTRA_MODULES at the repo root fails in Kconfig, so we stage a copy
# of the working tree (tracked and untracked, not ignored). One staging dir per
# build, so that builds can run concurrently.
STAGING_DIR="$SCRIPT_DIR/build/.module-staging/$(basename "$BUILD_DIR")"
echo "=== Preparing module staging dir for ZMK_EXTRA_MODULES ==="
rm -rf "$STAGING_DIR"
mkdir -p "$STAGING_DIR"
cd "$SCRIPT_DIR"
git ls-files -co --exclude-standard -z | while IFS= read -r -d '' file; do
    # Skip files deleted from the working tree, and nested repositories.
    [ -e "$file" ] || [ -L "$file" ] || continue
    [ -d "$file" ] && [ ! -L "$file" ] && continue
    cp -P --parents -- "$file" "$STAGING_DIR/"
done
# If this repo is also the west workspace, ./zephyr/ is the Zephyr checkout, so
# the module declaration has to come from the index.
if [ -e "$SCRIPT_DIR/zephyr/.git" ]; then
    git checkout-index -f --prefix="$STAGING_DIR/" -- zephyr/module.yml
fi

cd "$WORKSPACE"

echo "=== Building shield=$SHIELD board=$BOARD ${SNIPPET:+snippet=$SNIPPET }==="
echo "=== Build dir: $BUILD_DIR ==="

STUDIO_CMAKE_ARGS=()
if [ "$SNIPPET" = "studio-rpc-usb-uart" ]; then
    STUDIO_CMAKE_ARGS+=(-DCONFIG_ZMK_STUDIO=y)
fi

west build -s zmk/app -d "$BUILD_DIR" -b "$BOARD" ${SNIPPET:+-S "$SNIPPET"} -- \
    -DZMK_CONFIG="$STAGING_DIR/config" \
    -DSHIELD="$SHIELD" \
    -DZMK_EXTRA_MODULES="$STAGING_DIR" \
    "${STUDIO_CMAKE_ARGS[@]}" \
    "${CMAKE_EXTRA[@]}" \
    2>&1

echo "=== Build complete: $BUILD_DIR/zephyr/zmk.uf2 ==="
