# Agent Notes: crosses-36-zmk-template

## Project type

ZMK keyboard firmware configuration for a 36-key split keyboard with:
- nice!nano v2 halves (`crosses_left`, `crosses_right`)
- Seeed XIAO BLE dongle (`crosses_dongle`)
- Dongle screen (ST7789 LCD) via `machetie/zmk-dongle-screen`
- PMW3610 trackballs on both halves

This repo is a ZMK **config module**, not the ZMK source itself. The real ZMK, Zephyr, and external modules are fetched by `west`.

## Branches

- **`yolo-fixes`**: current working branch, built on `yolo` (`4f1af53`). Not tested on hardware.
- **`yolo`**: built on `dev/dongle`: pinned revisions, trackball processing on the dongle.
- **`dev/dongle`**: earlier working branch.
- **`main`**: base branch using upstream ZMK; use this as the starting point for new work.

Avoid `dev/dongle-reimplementation`: it was deleted because it set `BT_MAX_CONN=2` / `BT_MAX_PAIRED=2` on the central dongle, which broke split peripheral pairing.

## How to build

Use the local helper:

```bash
./zmk-build.sh crosses_left
./zmk-build.sh crosses_right
./zmk-build.sh "crosses_dongle dongle_screen" xiao_ble//zmk                      # BIOS
./zmk-build.sh "crosses_dongle dongle_screen" xiao_ble//zmk studio-rpc-usb-uart  # Studio
./zmk-build.sh "crosses_dongle dongle_screen" xiao_ble//zmk zmk-usb-logging -- -DCONFIG_ZMK_LOGGING_MINIMAL=n  # debug log
./zmk-build.sh settings_reset nice_nano@2//zmk
./zmk-build.sh settings_reset xiao_ble//zmk
./zmk-build.sh --collect   # replaces firmware/ with the built .uf2 files
```

**Do not build on the user's laptop.** Run `./zmk-build-remote.sh [targets]`, which builds on the host set in `git config zmk.buildHost` and copies the firmware back. `zmk-build.sh` is what runs on that host.

Requirements:
- Python venv at `~/Documents/git/zmk-workspace-venv`
- Zephyr SDK: `ZEPHYR_SDK_INSTALL_DIR` if set, else `~/zephyr-sdk-0.17.0` if present, else `/opt/zephyr-sdk-0.16.5-1`
- West workspace: this repo by default, or `ZMK_WORKSPACE`. Module revisions come from the workspace's own manifest: run `west update` after `config/west.yml` changes when this repo is the workspace. Another workspace may hold different revisions.

The script builds the **working tree** (tracked and untracked files that are not ignored). It copies them to `build/.module-staging/<build name>`, one directory per build, and points `ZMK_EXTRA_MODULES` there, because pointing it at the repo root fails in Kconfig. When the repo is also the west workspace, `./zephyr/` is the Zephyr checkout, so `zephyr/module.yml` alone is taken from the git index.

## Module / dependency rules

- Stay on **upstream ZMK** (`zmkfirmware/zmk`).
- Do not switch to the `cormoran` fork unless explicitly asked.
- External modules listed in `config/west.yml` are gitignored.
- **Revisions are pinned** in `config/west.yml` and `.github/workflows/build.yml`. Bump them deliberately.
  - `zmk-report-rate-limit` `10094cc`: limits whole X/Y frames and sends held-back motion at the end of the 8 ms window.
  - `zmk-dongle-screen` `3e9a7ff`: the modifier widget no longer calls LVGL from an interrupt, so the widget is on.
- If a build complains about a missing module or a stale `zephyr/`, run `west update` first.

## Key files

| File | Purpose |
|------|---------|
| `config/west.yml` | West manifest: ZMK commit, external modules |
| `build.yaml` | GitHub Actions / CI build matrix |
| `config/crosses.keymap` | Keymap shared by halves and dongle |
| `config/crosses.conf` | Kconfig for every build that uses the crosses keymap; merged after shield confs, so it wins |
| `boards/shields/crosses/crosses_common.dtsi` | Matrix transform, layout, split inputs and listeners; included by both halves and the dongle |
| `boards/shields/crosses/crosses_halves.conf` | Halves-only Kconfig; `crosses_left/right.conf` are symlinks to it |
| `boards/shields/crosses_dongle/crosses_dongle.conf` | Dongle-specific Kconfig (display, USB, pointing, radio) |
| `boards/shields/crosses/` | Left/right shield overlays and configs |
| `boards/shields/crosses_dongle/` | Dongle shield overlay (listener behaviour) |
| `zephyr/module.yml` | Tells Zephyr this repo is a module with `board_root: .` |
| `zmk-build.sh` | Build helper for one target |
| `zmk-build-remote.sh` | Builds all or named targets on the build host over SSH |

## Known decisions / pitfalls

- **The dongle has separate BIOS and Studio builds** (CI: `crosses_dongle_bios`, `crosses_dongle_studio`). The Studio snippet makes USB a composite CDC+HID device, which most BIOS/UEFI firmware cannot use for keyboard input. The BIOS build has no USB serial port (`CONFIG_BOARD_SERIAL_BACKEND_CDC_ACM=n` in `crosses_dongle.conf`); it has not been tested in a real BIOS.
- **Studio is unlocked** (`CONFIG_ZMK_STUDIO_LOCKING=n`) because no unlock key is bound.
- **Dongle RAM** was 84.8% (BIOS) and 89.1% (Studio) in CI run 66, on the older `yolo` code. Check the current figure at link time. If the dongle misbehaves under load, reducing `CONFIG_LV_Z_VDB_SIZE` frees RAM.
- **BLE pairing failures** are almost always caused by `BT_MAX_CONN` / `BT_MAX_PAIRED` being too low on the central, or by stale bonds. Use `settings_reset` and reflash all devices from the same build.
- **Kconfig placement:** put role-specific options in `crosses_halves.conf` or `crosses_dongle.conf`, never in `config/crosses.conf`.
- **Trackball processing runs on the dongle** (`crosses_dongle.overlay` listeners). The halves only rate-limit and forward raw X/Y.
- **Pointer behaviour:** right ball = pointer and raises Nav (layer 3) for 700 ms; left ball = scroll and never changes layer; Sym (hold Space) = 1/3-speed precision; Num = no auto-mouse. There is no separate mouse layer, by the user's choice. Known side effect: if Nav is held and the right ball is bumped, Nav can drop until the thumb key is pressed again. Fixing that needs a mouse-only layer.
- **Radio settings:** halves and dongle transmit at +8 dBm, and the dongle's split position event queue is 32.
- **The keymap image** `keymap-drawer/crosses-updated.svg` is drawn with keymap-drawer from `config/crosses.keymap`. Redraw it after keymap changes.

## Verification checklist for changes

1. If `config/west.yml` changed, run `west update` (when this repo is the workspace) and confirm the workspace has the pinned revisions.
2. Build all seven targets with `./zmk-build-remote.sh` (left, right, dongle BIOS, dongle Studio, dongle debug log, settings_reset for both boards).
3. Confirm 7 `.uf2` files in `firmware/`.
4. For dongle changes, check the RAM percentage at link time (keep below ~90%).
5. To flash after pairing or split changes: settings_reset all three, flash both halves, then the dongle last; power-cycle the dongle first, then the halves.
