# Progress Log: Linux on the Acer CB713-1W-38GC

This file logs the full conversion so far. Companion documents:
`docs/RESEARCH.md` (deep research and findings) and `README.md` (repo overview).

Last updated: 2026-12-24

## Mission

Install Linux with a complete driver complement on the Acer Chromebook 13
(CB713-1W-38GC). The board is `akali` and the baseboard is `nami`. The
hardware: Kaby Lake-R i5-8250U, Intel AC7265 WiFi/BT, DA7219 codec plus
MAX98357A amplifier and DMIC audio, Cr50 TPM, eMMC storage, and a 16 MB SPI
flash.

## Hardware quirks of this unit

- The side power button is non-existent. A cold boot requires a bridge across
  the power-button solder pads on the motherboard. All "hold
  Esc+Refresh+Power" recovery advice failed because of the button, not the
  timing.
- Power control from here on is shell commands (`reboot`, `poweroff`). The
  device operates on AC only and boots when you attach AC power. Opening the
  lid also triggers a boot. This behavior comes from the EC (the
  microcontroller that manages power and the keyboard).

## Phase 1: Research (completed)

We proposed three methods to extract drivers. We did all three.

| Method | Source | Result |
|---|---|---|
| 1. Live ChromeOS install | Dev-mode shell on the device | WiFi/BT identified: `8086:095a` AC7265 and `8087:0a2a` BT. Kernel `5.4.302`, sku `akali`, `iwlwifi-7265D-29.ucode` loads. The file is the same as in upstream linux-firmware. |
| 2. Recovery image (offline) | `chromeos_16267.66.0_nami_recovery...bin` (4.5 GB, in `downloads/`) via a Docker ROOT-A mount | `extracted/recovery-image/`: firmware manifest, UCM, CRAS, DPTF, chromeos-config YAML. Zero `.ko` modules. All drivers are built into the ChromeOS 5.4 kernel. |
| 3. Google source | Public ChromiumOS board overlay (Gitiles) | `extracted/chromeos-overlay/`: akali UCM, CRAS, and DPTF configurations, and model.yaml |

The research conclusion: no ChromeOS-only drivers or firmware are necessary.
Mainline 6.x kernels support all of the hardware (i915, AVS audio, iwlwifi,
btusb, cros_ec, Cr50 TPM, eMMC, UVC). The ChromeOS files serve as tuning
reference, not as necessary drivers. UCM (the ALSA configuration for a sound
card) and DPTF (the Intel thermal policy) are the useful parts. Full analysis
is in `docs/RESEARCH.md`.

### Method 1 in detail: exact commands (live device, VT-2 as root)

We did these commands on the VT-2 console of the device. Press
Ctrl+Alt+Refresh, log in as `chronos` with the dev-mode password, then do
`sudo -i`.

| Command | Output | What it established |
|---|---|---|
| `lspci -nn` | `01:00.0 Network Controller [0280]: Intel Corp Wireless 7265 [8086:095a] (rev 59)` | The WiFi PCI ID `8086:095a` shows an AC7265 (rev 59). It selects the `iwlwifi-7265D` firmware family. |
| `lsusb` | `8087:0a2a Intel Corp Bluetooth Wireless Interface` | BT is the Intel companion chip on USB. Linux uses `btusb` and the `ibt-hw-37.8...` firmware in linux-firmware. |
| `uname -r` | `5.4.302-23865-g6a3d9f7a6660` | The ChromeOS kernel on the device. It auto-updated past the 5.4.290 of the recovery image. |
| `cros_config /name` | `akali` | The definitive board/sku ID. It selects the correct UCM and DPTF configurations. |
| `dmesg \| grep -i iwlwifi` | `... loaded firmware version 29.ae1e381b.0 7265D-29.ucode op_mode iwlmvm` | The exact ucode file in use. It is the same file as in the recovery image (Method 2) and in upstream linux-firmware. Thus no ChromeOS-only firmware is necessary. |

We also took wide `dmesg` and `cros_config` dumps, then narrowed them to the
greps in this table.

## Phase 2: Device access (completed)

1. The 3-button recovery hold does not work. The keyboard replacement was for
   a touchscreen model with a side power button.
2. We entered recovery mode when we held Esc+Refresh and bridged the power
   solder pads on the board. A battery disconnect alone also forces recovery
   on nami.
3. We entered developer mode with Ctrl+D at the recovery screen. The
   OS-verification-off boot then succeeded. We signed into a guest session
   for WiFi.
4. `sudo` in guest crosh fails because of the `no_new_privs` flag. Use the
   VT-2 console instead (Ctrl+Alt+Refresh). Log in as `chronos` with the
   dev-mode password, then do `sudo -i`. A direct `root` login is rejected.
5. We tried SSH and stopped. sshd was flaky to enable, and PAM locked the
   account after 3 failed logins. VT-2 plus a USB stick became the working
   access and transfer method.

## Phase 3: Firmware preparation (completed)

1. We disabled WP (write protection) when we disconnected the battery. The
   device now operates on AC only and boots when you attach AC power. We made
   sure that WP was off with `crossystem wpsw_cur` and
   `flashrom -p internal --wp-status`. The battery is still disconnected.
2. We prepared a USB stick (`FWBACKUP`, exFAT).
3. We made two backups of the stock firmware before any flashing:
   - `stock-fw-manual.bin`, a manual `flashrom -p internal -r` dump
     (MD5 `b1dcf2122ec077e630f32b7e2bc01421`)
   - `stock-firmware-AKALI-20261223.rom`, the auto-backup of
     firmware-util.sh (MD5 `e0170472eef5b819bf23c4f932dc867b`)
   - Both files live on the FWBACKUP stick, on the Mac Desktop, and in
     `downloads/` (gitignored, see Phase 5).

### Backup verification analysis

- `scripts/compare-firmware.py` is an FMAP-aware diff tool that this project
  wrote. FMAP (the flash map that describes firmware regions) sits at
  `0xc10000`. The two backups differ in exactly SI_ALL, the first 2 MB (Intel
  descriptor plus ME). They are byte-identical across the full SI_BIOS region
  (14 MB): firmware slots, NVRAM, GBB/HWID, VPD, coreboot. VPD (the vital
  product data in firmware) holds the device-specific values.
- The flash descriptor masks host reads of SI_ALL, so flashrom pads the
  region. The manual dump holds 0xFF with about 369 real descriptor bytes
  leaked through. The dump of the script holds 0x00. This 2 MB is
  board-generic, not device-specific.
- Four false `__FMAP__` signatures in the image are an embedded error-message
  string. The full FMAP layout is decoded in `docs/RESEARCH.md`.
- Do not restore either backup as it is. A full write would leave SI_ALL
  blank and brick the device. A complete restorable image needs SI_ALL (2 MB)
  from the recovery-image shellball plus SI_BIOS (14 MB) from either backup.
  This task is open. See Next steps.

## Phase 4: MrChromebox Full ROM flash (completed)

1. We did `firmware-util.sh` from MrChromebox on the device. The Full ROM
   UEFI install completed on 2026-12-23. flashrom examined the write and
   found no error.
2. We rebooted and landed in the UEFI Shell (`Shell>`). The flash works.
   ChromeOS on eMMC no longer boots. This is expected and permanent.
3. Power off from the shell with `reset -s`. To power on, close and open the
   lid, or attach AC power again (the battery-less boot trigger). Lid-open
   boot is EC firmware behavior and survives the AP flash.
4. We considered RW_LEGACY (reversible, keeps the ChromeOS boot chain). We
   selected Full ROM for a clean UEFI install. The stock firmware backups
   preserve the way back.

## Current state

| Item | Status |
|---|---|
| Device firmware | MrChromebox Full ROM UEFI, flashed and functional |
| ChromeOS | No longer bootable (expected) |
| Battery | Disconnected (WP off). The device operates on AC and boots when you attach AC. |
| Power button | Non-existent. Use lid open, AC attach, or the solder-pad bridge. |
| Stock firmware backups | Saved as 2 files in 3 locations |
| Driver research | Completed. Mainline Linux covers everything. |
| Distro | Not yet chosen (Fedora recommended, kernel 6.1 or newer) |

## Next steps

1. [ ] Build a complete restorable stock image: splice SI_ALL from the
   recovery shellball plus SI_BIOS from a backup. Save it to the FWBACKUP
   stick.
2. [ ] Get a third USB stick (4 GB or larger) for the distro installer.
3. [ ] Write the installer USB on the Mac, boot it with UEFI, and install the
   distro.
4. [ ] Do the post-install checks: audio (speakers, headset DA7219, DMIC,
   HDMI), WiFi/BT, suspend (s2idle) plus battery life, top-row keys,
   cros_ec/TPM.

## Lessons for future work

- ChromeOS VT-2: log in as `chronos` with the dev password, then do
  `sudo -i`. Guest crosh `sudo` is blocked by `no_new_privs`. A direct
  `root` VT-2 login is rejected.
- ChromeOS flashrom: use `-p internal`, not `-p host`. `cmp` does not exist
  on ChromeOS, so use `md5sum`. `/tmp` clears at reboot, so fetch
  firmware-util.sh again in each session.
- The Intel flash descriptor masks host reads of SI_ALL. Dumps of that region
  hold padding, not real data. The value differs between flashrom builds.
- Docker extraction of the recovery image: a loop mount of a file on the
  macOS bind mount is unreliable. First, `dd` ROOT-A to container `/tmp`.
- The ChromeOS recovery screen can show black. Wait before you conclude a
  failure.
