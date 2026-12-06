# Kepyur ZERO 3W VRX — experimental image builder

This is source and an image-building workflow, NOT an already-built SD-card image. The build has not been run end to end; hardware, USB timing, HDMI compatibility and latency are unverified. Do not rely on this experimental receiver for flight until tested on the bench. This targets the recent Kepyur API used by `native/tools/kp_live.cpp` (analog/HDZero scan flags). Older revisions may not compile.

## Build from Windows using GitHub Actions

1. Create a new GitHub repository (public is suitable for the standard ARM64 runner; do not include private files). Extract this ZIP and put all its contents in the repository root, including `.github/workflows/build.yml`. If uploading via the web, verify the hidden `.github` directory is present in the resulting repository.
2. Go to Actions > Build Kepyur ZERO 3W SD image > Run workflow. The default base is the Armbian ZERO 3 Debian 13 minimal vendor-kernel download and its official checksum. If the links change, replace both URLs with the matching image and SHA links from https://armbian.com/boards/radxa-zero3. Select a Kepyur revision if desired; blank tracks upstream main at the moment of building. The build embeds the revision in `/etc/kepyur-source-revision`.
3. If the job succeeds, download `kepyur-zero3w-flash-image` from its Artifacts section. Unzip the Actions artifact to obtain `kepyur-zero3w.img.xz` and SHA256 file. Flash the `.img.xz` using balenaEtcher, or decompress it and flash the `.img` with a compatible imager. Use a 16 GB or larger microSD card. Flashing erases the selected card; verify the target before writing. Use microSD for initial tests, not eMMC.
4. Connect HDMI and a supported RTL8812BU adapter to the board's USB 3 host port, then power the board through the other USB-C port using a stable 5 V supply. No browser, desktop, login, keyboard or network is required for ordinary automatic receiver operation. A USB keyboard on a SuperSpeed hub is optional for controls.

## Local build (ARM64 Linux only)

Use a separate ARM64 Linux build host with root privileges, Internet access, at least 20 GB free disk, and the following host packages: `parted gdisk e2fsprogs xz-utils util-linux udev`. Download and verify the board-specific minimal image. Run `sudo bash build-image.sh base.img.xz kepyur-zero3w.img.xz`. This modifies a copy of a base image, not physical disks. It refuses non-ARM64 hosts and non-single-ext4-partition images. The builder preserves the original boot sectors, grows the root filesystem and compiles the receiver before imaging. If a build fails, no completed image is emitted. No shell commands on the target are necessary.

## Runtime

- Auto scans analog channels on boot and rescans every 20 seconds if no recent decoded picture. It blanks stale video after 750 ms instead of presenting a frozen picture as live.
- `1`–`8`: Raceband R1–R8, `S`: rescan, Up/Down: manual frequency +/- 1 MHz, `B`: switch single antenna / best antenna, `O`: toggle controls overlay, `F`: 4:3 / 16:9 scaling. Defaults: auto scan, single antenna, 4:3, monitor EDID resolution.
- Frame callback accepts actual picture dimensions (PAL/NTSC), maintains one newest frame buffer, and renders directly with SDL2 KMSDRM. No X11/Wayland server or Chromium required. No strips in this first version. Root systemd service restarts on process failure; SSH disabled and root password locked. Linux itself, including its shell binary, remains installed for maintenance, but no interactive shell is required or displayed on tty1.
- Supported USB IDs: 2357:0115, 2357:012d, 2357:0138, 0bda:b812 (upstream lists the last one as untested). USB preparation unbinds the adapter's driver and requests USB 3 mode if needed. Use one adapter. Some hardware will not switch or enumerate correctly and is unverified.
- To set a fixed boot channel, edit `/etc/default/kepyur-vrx` on the mounted card: e.g. `VRX_FREQUENCY=5769`. If SDL selects the wrong DRM device, try `SDL_KMSDRM_DEVICE_INDEX=1`. Do not confuse board video output resolution with decoded analog picture resolution.
- Recovery: mount the SD card from a separate Linux computer to change the configuration or inspect persistent journal if available. Serial boot messages may remain on UART. First boot kernel output on HDMI is not ruled out by this configuration.

## Validation before flight

Confirm USB SuperSpeed, 50/60-field playback, PAL/NTSC colour, lock recovery, temperature, frame drops and glass-to-glass latency with a camera/LED and high-speed video. No guaranteed latency or frame rate on RK3566. Bench-test loss of signal and hotplug. KMSDRM/Mesa may need adjustment for the chosen vendor kernel. If the frontend build fails because upstream changed its API, use a compatible revision or adapt `vrx.cpp`. The official image may change partition layout, which this script intentionally rejects rather than guessing.

## Sources

- https://github.com/gilankpam/kepyur (GPL-2.0)
- https://github.com/gilankpam/wifi-sdr (upstream pinned as submodule)
- https://armbian.com/boards/radxa-zero3
- https://docs.radxa.com/en/zero/zero3/getting-started/install-os

The included frontend is GPL-2.0-only; upstream source/submodules and the added frontend remain in the generated image under `/usr/local/src/kepyur`. No upstream source or binary is bundled in this builder ZIP.
