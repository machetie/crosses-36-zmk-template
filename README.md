# Crosses 36 ZMK Firmware

ZMK firmware configuration for the **Crosses 36** split keyboard: two nice!nano v2 halves, a Seeed XIAO BLE dongle with a screen (ST7789 LCD), and a PMW3610 trackball on each half.

The halves are BLE split peripherals. The dongle is the central (the device the halves connect to) and talks to the computer.

Nothing on the `yolo-fixes` branch has been tested on hardware yet.

## Keymap

Drawn from `config/crosses.keymap`, which is the reference. Bluetooth keys are numbered from 1 in the image, from 0 in the keymap.

![Keymap](keymap-drawer/crosses-updated.svg)

## Controls

A layer is an alternative set of key functions that is active while you hold its key.

| Thumb key (left to right) | Tap | Hold |
|---|---|---|
| Left 1 | Esc | Left Ctrl |
| Left 2 | Tab | Nav (layer 3) |
| Left 3 | Enter | Left GUI |
| Right 1 | Space | Sym (layer 2) |
| Right 2 | Backspace | Num (layer 1) |
| Right 3 | Delete | Nav (layer 3) |

- **Home-row mods:** hold A, S, D or F for GUI, Alt, Ctrl or Shift. Hold J or K for right Shift or right Ctrl.
- **Right ball = pointer.** Moving it turns on Nav for 700 ms. S, D and F on Nav are right, middle and left click; R and V positions scroll up and down. Those five keys keep Nav on; other keys turn it off early. It does not activate if you pressed a key within the last 250 ms.
- **Left ball = scroll.** It never changes layer.
- **Precision:** hold Space (Sym) and the pointer moves at 1/3 speed.
- **Digits:** while you hold Num, moving the pointer does not turn on Nav, so digits stay digits.
- **Bluetooth and output:** on Nav, the Z position clears the current Bluetooth profile (`BT_CLR`) and the C position switches between USB and Bluetooth output (`OUT_TOG`). On Num, the Y, H and N positions select Bluetooth profiles 2, 1 and 0.

Known side effect: there is no separate mouse layer (by choice), so if you are holding Nav and bump the right ball, Nav can drop until you press the thumb key again. Fixing this needs a mouse-only layer.

## Branches

- **`main`**: original keyboard config on upstream ZMK. Nothing is pinned.
- **`dev/dongle`**: earlier dongle working branch.
- **`yolo`**: built on `dev/dongle`, with pinned revisions and trackball processing on the dongle.
- **`yolo-fixes`**: built on `yolo` (`4f1af53`). This document describes it.

> Do **not** use `dev/dongle-reimplementation`. It was deleted because it set `BT_MAX_CONN=2` / `BT_MAX_PAIRED=2` on the central, which broke split peripheral pairing.

## Build targets

| Target | Board | Shield | Local `.uf2` name in `firmware/` |
|---|---|---|---|
| Left half | `nice_nano@2//zmk` | `crosses_left` | `crosses_left_nice_nano_2__zmk.uf2` |
| Right half | `nice_nano@2//zmk` | `crosses_right` | `crosses_right_nice_nano_2__zmk.uf2` |
| Dongle, BIOS | `xiao_ble//zmk` | `crosses_dongle dongle_screen` | `crosses_dongle_dongle_screen_xiao_ble__zmk.uf2` |
| Dongle, Studio | `xiao_ble//zmk` | `crosses_dongle dongle_screen` | `crosses_dongle_dongle_screen_xiao_ble__zmk_studio-rpc-usb-uart.uf2` |
| Dongle, debug log | `xiao_ble//zmk` | `crosses_dongle dongle_screen` | `crosses_dongle_dongle_screen_xiao_ble__zmk_zmk-usb-logging.uf2` |
| Settings reset (halves) | `nice_nano@2//zmk` | `settings_reset` | `settings_reset_nice_nano_2__zmk.uf2` |
| Settings reset (dongle) | `xiao_ble//zmk` | `settings_reset` | `settings_reset_xiao_ble__zmk.uf2` |

CI (`build.yaml`) names the three dongle builds `crosses_dongle_bios`, `crosses_dongle_studio` and `crosses_dongle_debug_log`.

- **BIOS** is the build without Studio or logging. It has no USB serial port, because a composite USB device breaks keyboard input in most BIOSes. It has not yet been tested in a real BIOS.
- **Studio** adds the ZMK Studio connection (live keymap editing) over USB serial. It is unlocked, because no unlock key is bound.
- **Debug log** prints ZMK logs on USB serial.

## Building

Requirements:

- The Python venv at `~/Documents/git/zmk-workspace-venv`.
- A Zephyr SDK. The script uses `ZEPHYR_SDK_INSTALL_DIR` if set, else `~/zephyr-sdk-0.17.0` if it exists, else `/opt/zephyr-sdk-0.16.5-1`.
- A west workspace holding `zmk/`, `zephyr/` and the modules. This repo is the default; set `ZMK_WORKSPACE` to use another one. Module revisions come from the workspace's own manifest, so when this repo is the workspace, run `west update` after `config/west.yml` changes. Another workspace may hold different revisions.

```bash
./zmk-build.sh crosses_left
./zmk-build.sh crosses_right
./zmk-build.sh "crosses_dongle dongle_screen" xiao_ble//zmk
./zmk-build.sh "crosses_dongle dongle_screen" xiao_ble//zmk studio-rpc-usb-uart
./zmk-build.sh "crosses_dongle dongle_screen" xiao_ble//zmk zmk-usb-logging -- -DCONFIG_ZMK_LOGGING_MINIMAL=n
./zmk-build.sh settings_reset nice_nano@2//zmk
./zmk-build.sh settings_reset xiao_ble//zmk
./zmk-build.sh --collect   # replaces firmware/ with the built .uf2 files
```

To build on another machine instead, use `./zmk-build-remote.sh`. It sends the working tree over SSH, fetches the pinned modules when `config/west.yml` changes, builds every target (or only those you name, such as `left bios`) and copies the `.uf2` files back to `firmware/`. Set the host once with `git config zmk.buildHost user@host`; the script header lists what the host needs.

The script builds the working tree: tracked and untracked files that are not ignored. You do not need to `git add` first.

## Flashing this version

1. Flash `settings_reset` to all three devices (both halves and the dongle).
2. Flash both halves.
3. Flash the dongle last.
4. Power-cycle the dongle first, then the halves. Pairing is automatic.

## Tuning

| What to tune | Where |
|---|---|
| Scroll speed, precision speed, auto-mouse layer and timeout | `boards/shields/crosses_dongle/crosses_dongle.overlay` |
| Sensor CPI, axis swap and invert | `boards/shields/crosses/crosses_left.overlay`, `crosses_right.overlay` |
| Matrix, layout, split inputs, listeners (shared by all three) | `boards/shields/crosses/crosses_common.dtsi` |
| Halves' Kconfig (sleep, BLE, sensor timing, rate limit) | `boards/shields/crosses/crosses_halves.conf` (left and right `.conf` are symlinks to it) |
| Dongle Kconfig | `boards/shields/crosses_dongle/crosses_dongle.conf` |
| Settings for all builds that use the keymap | `config/crosses.conf` (merged after the shield files, so it wins) |

Each half sends raw trackball motion, limited to one report per 8 ms; scroll mapping, precision and auto-mouse run on the dongle, so retuning those only needs a dongle flash. USB polling is 1000 Hz. Both the halves and the dongle transmit at +8 dBm.

All revisions in `config/west.yml` and the CI workflow are pinned to commits; bump them on purpose. This repo is a ZMK **config module**: ZMK, Zephyr and the external modules are fetched by `west` into gitignored directories.
