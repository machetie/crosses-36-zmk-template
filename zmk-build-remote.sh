#!/usr/bin/env bash
# Build the firmware on another machine and copy the .uf2 files to firmware/.
#
# Usage: ./zmk-build-remote.sh            build every target
#        ./zmk-build-remote.sh left bios  build only these
# Targets: left right bios studio log reset_halves reset_dongle
#
# Host: $ZMK_BUILD_HOST, or once per clone: git config zmk.buildHost user@host
# The host needs ~/zmk-build/venv (west, cmake, ninja, Zephyr's requirements)
# and ~/zmk-build/zephyr-sdk. Everything there lives in ~/zmk-build.

set -eo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
HOST="${ZMK_BUILD_HOST:-$(git config zmk.buildHost || true)}"
[ -n "$HOST" ] || { echo "Set ZMK_BUILD_HOST or git config zmk.buildHost" >&2; exit 1; }

ALL="left right bios studio log reset_halves reset_dongle"
TARGETS="${*:-$ALL}"
for t in $TARGETS; do
    case " $ALL " in *" $t "*) ;; *) echo "Unknown target: $t (one of: $ALL)" >&2; exit 1 ;; esac
done

# Send the working tree: tracked and untracked files that are not ignored.
TREE="$(mktemp -d)"
trap 'rm -rf "$TREE"' EXIT
git ls-files -co --exclude-standard -z | while IFS= read -r -d '' f; do
    if [ -f "$f" ] || [ -L "$f" ]; then cp -P --parents -- "$f" "$TREE/"; fi
done
ssh "$HOST" 'mkdir -p ~/zmk-build/src ~/zmk-build/workspace'
rsync -a --delete --exclude=/.git --exclude=/build --exclude=/firmware "$TREE/" "$HOST:zmk-build/src/"

ssh "$HOST" bash -s -- $TARGETS <<'REMOTE'
set -eo pipefail
exec 9>~/zmk-build/lock
flock -n 9 || { echo "Another build is running on this host" >&2; exit 1; }
cd ~/zmk-build
source venv/bin/activate
export ZMK_VENV="$PWD/venv" ZMK_WORKSPACE="$PWD/workspace" ZEPHYR_SDK_INSTALL_DIR="$PWD/zephyr-sdk"
export CMAKE_BUILD_PARALLEL_LEVEL=3 # three targets run at once

# Fetch the modules only when the pins change.
if ! cmp -s src/config/west.yml workspace/.updated-west.yml; then
    mkdir -p workspace/config
    cp src/config/west.yml workspace/config/
    cd workspace
    [ -d .west ] || west init -l config
    west update --fetch-opt=--filter=tree:0 > ../west.log 2>&1 || { tail -20 ../west.log; exit 1; }
    west zephyr-export > /dev/null
    cp config/west.yml .updated-west.yml
    cd ..
fi

# zmk-build.sh lists files with git; zephyr/ is ignored, so add its module.yml.
cd src
[ -d .git ] || git init -q
git add -A
git add -f zephyr/module.yml

DONGLE="crosses_dongle dongle_screen"
build() {
    local t="$1" a
    case "$t" in
        left) a=(crosses_left) ;;
        right) a=(crosses_right) ;;
        bios) a=("$DONGLE" xiao_ble//zmk) ;;
        studio) a=("$DONGLE" xiao_ble//zmk studio-rpc-usb-uart) ;;
        log) a=("$DONGLE" xiao_ble//zmk zmk-usb-logging -- -DCONFIG_ZMK_LOGGING_MINIMAL=n) ;;
        reset_halves) a=(settings_reset nice_nano@2//zmk) ;;
        reset_dongle) a=(settings_reset xiao_ble//zmk) ;;
    esac
    if ./zmk-build.sh "${a[@]}" > "../$t.log" 2>&1 < /dev/null; then
        echo "$t: ok $(grep -E '^ +RAM:' "../$t.log" | tr -s ' ')"
    else
        echo "$t: FAILED"; tail -30 "../$t.log"; return 1
    fi
}

rm -rf build
failed=0
for t in "$@"; do
    while [ "$(jobs -rp | wc -l)" -ge 3 ]; do sleep 0.2; done
    build "$t" &
    pids+=($!)
done
for p in "${pids[@]}"; do wait "$p" || failed=1; done
[ "$failed" = 0 ] || exit 1
./zmk-build.sh --collect > /dev/null
REMOTE

mkdir -p firmware
rsync -a "$HOST:zmk-build/src/firmware/" firmware/
echo "Firmware copied to $PWD/firmware"
