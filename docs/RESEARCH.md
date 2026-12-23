# Running Linux on the Acer Chromebook 13 (CB713-1W-38GC) — Research

Status: research complete; extraction/validation pending.
Date: 2026-11-03.

## 1. Device identification (verified)

| Item | Value | Source |
|---|---|---|
| Marketing name | Acer Chromebook 13 / Chromebook 713 (enterprise) | Google recovery index |
| Model | CB713-1W-38GC (clamshell; `1WN` = Spin 13 convertible) | recovery.json, MrChromebox db |
| ChromeOS HWID | `AKALI` (hwidmatch `^AKALI .*`) | recovery.json |
| Board / baseboard | `akali` / `nami` | overlays, MrChromebox db |
| SoC | Intel Kaby Lake-R, i5-8250U (4C/8T), UHD Graphics 620 | reviews (Android Authority, Notebookcheck) |
| Display | 13.5" IPS 2256×1504 (3:2), **non-touch** | Digital Trends review ("doesn't even boast a touch display") |
| RAM / storage | 8 GB LPDDR3 / 64 GB eMMC (review units; 38GC same family) | Android Authority, Notebookcheck |
| Battery / charging | ~59.9 Wh (AP15O5L), 45 W USB-C PD | replacement-part listings |
| Recovery image | `chromeos_16267.66.0_nami_recovery_stable-channel_NamiMPKeys-v10.bin` (Chrome 137.0.7151.137, zip ~1.78 GB) | recovery.json |

Recovery image URL (also covers akali360/ekko/bard/pantheon/sona/syndra/vayne):
```
https://dl.google.com/dl/edgedl/chromeos/recovery/chromeos_16267.66.0_nami_recovery_stable-channel_NamiMPKeys-v10.bin.zip
```

### Per-model config verified from the public ChromiumOS overlay

From `overlay-nami/chromeos-base/chromeos-config-bsp/files/model.yaml`
(akali, SKU `0x29E1`):

- Clamshell — no accelerometer/gyro, `rmad` (tablet-mode RMA) disabled
- **Keyboard backlight: yes** (inherits board default `has-keyboard-backlight`)
- **Ambient light sensor: no** (default `0`; only base `nami` SKU has one)
- Keyboard includes **side buttons** (volume/power) — board USE flag
- Camera: 1× USB front camera, no autofocus (UVC class)
- **No fingerprint reader** (no fingerprint config for any nami model in the
  public model.yaml)
- Touchpad with wakeup enabled
- TPM: **Cr50 (Google Security Chip), TPM 2.0** (`cr50_onboard` USE flag)
- Bluetooth: overlay notes "the Bluetooth controller on nami is AC7265"
  (same flag used across the reef/coral/eve/fizz/rammus era of Intel
  Chromebooks — likely refers to the BT firmware family; see §4)
- DPTF thermal policy shipped per-model (`akali/dptf.dv`)

## 2. Hardware inventory vs. mainline Linux (kernel 6.x)

| Subsystem | Hardware | Mainline driver | Status |
|---|---|---|---|
| GPU | UHD Graphics 620 (KBL) | `i915` | ✅ mainline |
| CPU power/thermal | KBL-R U-series | `intel_rapl`, `x86_pkg_temp_thermal`, `proc_thermal` | ✅ mainline |
| Audio (speakers) | MAX98357A I2S amp | `snd-soc-avs` + `avs_max98357a` | ✅ verified in `sound/soc/intel/avs/boards/max98357a.c` |
| Audio (headset) | Dialog DA7219 | `avs_da7219` | ✅ verified in alsa-ucm-conf `ucm2/Intel/avs/avs_da7219/` + kernel AVS boards |
| Audio (mics) | DMIC array | `avs_dmic` | ✅ topology `intel/avs/dmic-tplg.bin` in linux-firmware |
| Audio (HDMI) | HDA codec on PCH B0D2 | `hdaudioB0D2` | ✅ topology `intel/avs/hda-808628xx-3ep-tplg.bin` |
| Audio firmware | AVS/SOF DSP fw + topologies | — | ✅ `intel/avs/*-tplg.bin`, `intel/avs/skl|cnl/` in linux-firmware; legacy SST `intel/dsp_fw_kbl_*.bin` also present |
| Audio UCM | — | alsa-ucm-conf | ✅ `ucm2/Intel/avs/{avs_da7219,avs_max98357a}/` upstream (Google/Coral/Acer device entries included) |
| WiFi | Intel Wireless-AC 7265 (`iwlwifi-7265D-29.ucode`) | `iwlwifi` | ✅ **confirmed**: it's the only WiFi firmware in the nami recovery image; upstream linux-firmware carries the identical file |
| Bluetooth | Intel 7265 (`ibt-hw-37.8.10-fw-22.50.19.14.f.bseq`) | `btusb` | ✅ **confirmed**: image firmware + baseboard flag `bluetooth_chip_ac7265`; same file upstream |
| Storage | eMMC 5.x | `sdhci-acpi` | ✅ mainline |
| Touchpad | I2C-HID | `i2c_hid_acpi`, `i2c-designware` | ✅ mainline |
| Keyboard | PS/2 (AT Translated), ChromeOS top row | `atkbd` | ✅ mainline; top-row needs userspace remap (udev hwdb — most modern DEs ship this) |
| EC (battery/fan/backlight/temps/PD) | ChromeOS EC | `mfd cros_ec`, `cros-ec-*` | ✅ mainline |
| USB-C / PD | TCPC + PPC via EC | `typec`, cros EC PD | ✅ mainline (charge control via EC) |
| Camera | USB UVC | `uvcvideo` | ✅ mainline |
| TPM | Cr50 (SPI/I2C) | `tpm_tis_spi_cr50` / `tpm_tis_i2c_cr50` | ✅ verified in `drivers/char/tpm/` |
| Thunderbolt | none — USB-C is DP-altmode + PD only | — | n/a |
| Suspend | s2idle | — | ✅ works on KBL Chromebooks on modern kernels (validate) |

**Conclusion:** nothing in this laptop requires an out-of-tree or ChromeOS-only
driver. The ChromeOS 5.4 kernel the device ships with builds nearly everything
into the kernel image (`/lib/modules` is close to empty), so there are no driver
*modules* to transplant — the durable artifacts are firmware blobs (already in
`linux-firmware`) and audio configs (already in `alsa-ucm-conf`, and publicly
available in the ChromiumOS overlays).

ChromeOS audio naming, for reference when reading configs:

- ChromeOS 5.4 (what the recovery image runs): single card `kblda7219max`
  (SST driver), UCM at `/usr/share/alsa/ucm/kblda7219max.{conf,HiFi.conf}`.
- Mainline/kernelnext: four AVS cards — `avs_da7219`, `avs_max98357a`,
  `avs_dmic`, `hdaudioB0D2` — matched via ACPI HIDs in
  `sound/soc/intel/avs/board_selection.c`.

## 3. Boot options for Linux

1. **Stock firmware, dev mode, RW_LEGACY (SeaBIOS)** — keeps ChromeOS on disk,
   boots legacy OS from USB. Supported for nami (no `kbl_rwl18` restriction in
   MrChromebox's device DB). Workable for testing, awkward for daily use.
2. **Stock firmware, dev mode, USB boot (Ctrl+U)** — ChromeOS-style boot;
   distro support is patchy. Not recommended.
3. **MrChromebox Full ROM UEFI (coreboot + edk2)** — replaces the stock
   firmware; device becomes a standard UEFI laptop; any distro installs
   natively. **Recommended.** Support confirmed in MrChromebox's device DB:
   `["AKALI*"]="Acer Chromebook 13 / Spin 13 [CB713-1W/1WN]|KBL|nami||"`
   (no `noUEFI` flag). Flash with `firmware-util.sh` from
   <https://github.com/MrChromebox/scripts>. Requires disabling hardware write
   protection (nami-family: disconnect the internal battery — follow the
   MrChromebox docs for akali). **Back up the stock firmware first** (the
   utility does this automatically; keep the dump safe).
4. ChromeOS Flex is *not* a path to a native full-driver Linux install (and
   akali is not on its supported list anyway).

Prerequisite either way: entering developer mode **wipes user data** on the
device — do this before relying on anything stored locally.

## 4. The three proposed extraction methods

### Method 1 — Extract from the live ChromeOS install (SSH/console)

**Best for:** definitive runtime hardware inventory (exact WiFi/BT module,
loaded firmware files) and sanity data (`cros_config` output, EC info).

Steps:
1. Enter developer mode (Esc+Refresh+Power → Ctrl+D). Wipes stateful.
2. After setup, enable debug features and SSH:
   `sudo crossystem dev_boot_signed_only=0`, then enable the debugd SSH
   feature (`/usr/libexec/debugd/helpers/dev_features_ssh`) or use the
   VT-2 console (Ctrl+Alt+F2) with `chromeos-setdevpasswd`.
3. Inventory commands worth capturing:
   ```sh
   cros_config /                     # full verified model config (SKU etc.)
   ectool version && ectool info     # EC build + battery/temp state
   lspci -nn                         # WiFi module PVID/DID (iwlwifi target)
   lsusb                             # BT USB VID:PID (7265=8087:0a2a / 9560=8087:0aaa)
   lsmod                             # (expect almost nothing — built-in)
   dmesg | grep -iE 'firmware|iwl|i915|cros'   # which fw files load at boot
   uname -a && cat /proc/version
   ```
4. Files worth copying off the device (rootfs is dm-verity read-only — reading
   is fine):
   - `/usr/share/alsa/ucm/` (ChromeOS UCM for the 5.4 SST path — reference only)
   - `/etc/cras/`, `/etc/dptf/`
   - `/lib/modules/$(uname -r)` (near-empty; confirms the built-in claim)
   - `/usr/share/chromeos-config/yaml/config.yaml` (full unibuild model DB)

**Caveats:** dev-mode transition wipes user data; most of `/lib/firmware`
mirrors upstream `linux-firmware`, so bulk-copying it adds nothing.

### Method 2 — Extract from the recovery image (offline)

**Status: COMPLETE (2026-11-03).** Image downloaded (see §1 URL), ROOT-A
(partition 3, ext4) mounted read-only in a Docker `debian:bookworm`
container via [`scripts/extract-recovery.sh`](../scripts/extract-recovery.sh);
artifacts in [`extracted/recovery-image/`](../extracted/recovery-image/).

Findings (kernel `5.4.290-23797-ga71c294d6335`):

- **Drivers are 100% built into the kernel image** — `/lib/modules/5.4.290…/`
  contains only module metadata (`modules.builtin` etc.); **zero `.ko` files**.
  This conclusively settles the "extract ChromeOS drivers" question: there
  are no driver modules to transplant.
- **WiFi/BT = Intel Wireless-AC 7265** — the only WiFi firmware in
  `/lib/firmware` is `iwlwifi-7265D-29.ucode`, plus `ibt-hw-37.8.10-*` BT
  firmware. Both files exist verbatim in upstream linux-firmware
  (`intel/iwlwifi/iwlwifi-7265D-29.ucode`, `intel/ibt-hw-37.8.10-fw-22.50.19.14.f.bseq`).
- `/lib/firmware` holds only 57 files. Everything mainline needs is upstream:
  AVS topologies (`intel/avs/{da7219,dmic,max98357a,hda-808628xx-3ep}-tplg.bin`)
  and DSP firmware (`intel/avs/{skl,cnl}/`). ChromeOS-only blobs —
  `9d71-GOOGLE-NAMIMAX-0-tplg.bin`, `dsp_fw_kbl_*`,
  `dsp_fw_578A29B8-…` (DA7219 boot fw for the legacy SST path),
  `cros-pd/{zinger,dingdong,hoho}_*` — belong to the 5.4 SST audio path or
  ChromeOS PD accessories and are **not needed by a mainline AVS install**.
- Full manifest preserved: `extracted/recovery-image/firmware-manifest.txt`.
- UCM: akali's installed 5.4 UCM lives at `ucm/kblda7219max.akali/` — content
  is identical to the overlay's `audio-5_4/ucm-config/` (only the install
  name gains the `.akali` suffix).
- CRAS + DPTF per-model configs extracted for all nami variants
  (`cras/akali/`, `dptf/akali/dptf.dv`, …).
- `chromeos-config/yaml/` from the image adds the private overlay's view:
  marketing name **"Acer Chromebook 13 (CB713-1W)"**, brand code `KXUH`,
  key-id `AKALI`; akali ships **no touchscreen firmware** (only the Spin
  `akali360` does — non-touch confirmed from Google's own DB); Elan touchpad
  firmware `elan_i2c_187.0.bin`; AP/EC firmware `Nami.10775.145.0` /
  `Nami_EC.10775.145.0`.

**Best for:** a complete, self-contained, reproducible artifact set without
touching the device.

Image: see §1 URL (~1.78 GB zip → ~4.5 GB raw disk image).

Extraction is automated by `scripts/extract-recovery.sh` (Docker required).
Manual steps, if ever needed:

On macOS, ext4 loop-mounting needs a Linux environment — Docker Desktop works
(privileged container can create loop devices):

```sh
unzip chromeos_16267.66.0_nami_recovery_stable-channel_NamiMPKeys-v10.bin.zip
docker run --rm -it --privileged -v "$PWD":/work debian:bookworm bash
```
Inside the container:
```sh
apt-get update && apt-get install -y util-linux
partx -s /work/chromeos_16267.66.0_nami_recovery_stable-channel_NamiMPKeys-v10.bin
# ROOT-A is partition 3; note its start sector, then:
mkdir -p /mnt/rootfs
mount -o ro,loop,offset=$((START_SECTOR * 512)) \
  /work/chromeos_16267.66.0_nami_recovery_stable-channel_NamiMPKeys-v10.bin /mnt/rootfs
```
Extract from `/mnt/rootfs`:
- `/lib/firmware/` — then diff against upstream linux-firmware to isolate any
  ChromeOS-only blobs (expect almost none that matter for akali)
- `/usr/share/alsa/ucm/kblda7219max*` — 5.4 UCM (reference)
- `/etc/cras/`, `/etc/dptf/`
- `/usr/share/chromeos-config/yaml/config.yaml` — per-SKU hardware map
  (also answers WiFi/BT module variants definitively)
- `/lib/modules/<ver>` — confirms built-in drivers

**Caveats:** rootfs is dm-verity protected but mounts read-only without issue;
don't try to mount rw. 1.8 GB download; requires Docker/VM on macOS.

### Method 3 — Extract from Google source (public Gitiles)

**Status: COMPLETE (2026-11-03).** All akali config files vendored into
[`extracted/chromeos-overlay/`](../extracted/chromeos-overlay/) via
[`scripts/fetch-overlay.sh`](../scripts/fetch-overlay.sh) (re-runnable).

**Best for:** all configuration files — everything relevant to *akali* is
already public. Nothing to "extract" in the hard sense; just fetch files.

Key locations (all fetched and verified during this research; akali files
now vendored in `extracted/chromeos-overlay/`):

- Board overlays:
  `https://chromium.googlesource.com/chromiumos/overlays/board-overlays/+/main/overlay-nami/`
  - `chromeos-base/chromeos-config-bsp/files/model.yaml` — vendored
    (`extracted/chromeos-overlay/model.yaml`); SKU map, power,
    keyboard-backlight, camera, thermal, audio selection (decoded in §1)
  - `chromeos-base/chromeos-config-bsp/files/include/audio-latest.yaml` —
    vendored; **the 2024+ audio install map**: ChromeOS itself now ships UCM2
    per-card configs for the mainline AVS cards (`avs_da7219`,
    `avs_max98357a`, `avs_dmic`, `hdaudioB0D2`), installed to
    `/usr/share/alsa/ucm/<card>.<suffix>/` — the same directory layout
    `alsa-ucm-conf` uses upstream. Akali's exact configs are vendored at
    `extracted/chromeos-overlay/akali/audio-latest/ucm-config/` and are
    directly usable as reference/drop-in for a mainline install.
  - `chromeos-base/chromeos-bsp-nami/files/akali/` — vendored:
    - `audio-5_4/{ucm,cras}-config/` — ChromeOS 5.4 SST card `kblda7219max`
      (reference only; superseded by `audio-latest` for mainline)
    - `audio-latest/{ucm,cras}-config/` — **mainline AVS/UCM2 configs**
      (this is the set a kernel-6.x install cares about)
    - `bluetooth/main.conf` (BlueZ DeviceID `00E0:2472`)
    - `dptf.dv` — thermal policy (binary DPTF datavault; participants
      B0D4/TCHG/TSR0-2)
    - `audio-4_4/` — not vendored (legacy 4.4 kernel, irrelevant)
  - `profiles/base/make.defaults` — verified directly: kernel 5.4 default
    (`-kernel-4_4 kernel-5_4`), Cr50 (`cr50_onboard`), keyboard backlight,
    side buttons in keyboard matrix, and the explicit note
    `# The Bluetooth controller on nami is AC7265`
  - `media-libs/lpe-support-topology/` (legacy audio DSP topology)
- ChromiumOS kernel (nami branch is `chromeos-5.4`):
  `https://chromium.googlesource.com/chromiumos/third_party/kernel/+/chromeos-5.4`
  — only needed if porting ChromeOS-specific patches; mainline covers this hw.
- linux-firmware mirror (same content as upstream):
  `https://chromium.googlesource.com/chromiumos/third_party/linux-firmware`
- **Not public:** `overlay-nami-private` (AP/EC firmware blobs, fingerprint
  firmware). Irrelevant for a Linux install: AP firmware is replaced by
  coreboot (MrChromebox), EC firmware already lives on the EC, and this SKU has
  no fingerprint reader.

### Method comparison

| | Live SSH | Recovery image | Google source |
|---|---|---|---|
| Requires touching the device | yes (dev-mode wipe) | no | no |
| Requires Linux env on macOS | no | yes (Docker) | no |
| Download size | — | ~1.8 GB | KBs (selective) |
| Runtime truth (lsusb/dmesg/cros_config) | ✅ best | partial (config DB) | ✅ (model.yaml) |
| Firmware blobs | ✅ | ✅ complete | ✅ (linux-firmware mirror) |
| Audio/thermal/CRAS configs | ✅ | ✅ | ✅ (public, per-variant) |
| Kernel drivers | built-in (not transplantable) | built-in (not transplantable) | source (chromeos-5.4) |

## 5. Recommendation

1. **Don't try to port ChromeOS drivers.** They're built into a 5.4 kernel
   image; the hardware they drive is already supported by mainline 6.x kernels.
   A current distro (Debian 13 / Fedora / Arch / Ubuntu 24.04+) gives a full
   driver complement out of the box: i915, AVS audio with upstream firmware +
   UCM2, iwlwifi + btusb, cros_ec, Cr50 TPM, UVC camera, eMMC, typec.
2. **Boot path:** MrChromebox Full ROM UEFI (`firmware-util.sh`), after backing
   up stock firmware and disabling hardware WP (battery disconnect on nami).
   For a trial run first, RW_LEGACY or a live USB from the stock firmware also
   works.
3. **Use extraction once, for verification:** the only genuinely unknown items
   are the exact WiFi/BT module (Method 1 `lspci`/`lsusb`, or Method 2/3 config
   DB). Vendor the public overlay configs (UCM/CRAS/dptf) into this repo as
   reference material if desired — they're BSD-licensed.
4. **Post-install config work** (the actual "driver complement" gaps on a
   generic distro): ChromeOS top-row keyboard remapping (udev hwdb), verifying
   speaker/headset/internal-mic routing through the AVS UCM, suspend/resume and
   battery-life validation.

## 6. Open items

- [x] Enter developer mode — done. **Note:** this unit's side power button is
      non-functional; recovery was entered by holding Esc+Refresh and bridging
      the power-button solder pads on the motherboard. All Esc+Refresh+Power
      timing advice is moot on this unit — the button was the failure all
      along. (Battery disconnect also forces recovery on nami, no keys
      needed.) Power transitions from here on should use `sudo reboot` /
      `sudo poweroff` from the shell, never the button.
- [x] Dev shell access works. **Gotcha:** on this ChromeOS build, `sudo` in
      the crosh shell fails in **Guest mode** ("no new privileges flag is
      set") — newer builds set `no_new_privs` on guest sessions.
      Workaround: VT-2 console (Ctrl+Alt+Refresh) as `root` with empty
      password, or sign in with a real Google account.

- [x] Confirm exact WiFi/BT module: **Intel Wireless-AC 7265** — only
      `iwlwifi-7265D-29.ucode` in the nami recovery image (Method 2) +
      baseboard `bluetooth_chip_ac7265` flag (Method 3); firmware identical
      in upstream linux-firmware. **Verified live (Method 1, dev mode):**
      `lspci` → `8086:095a Intel Wireless 7265 (rev 59)`, `lsusb` →
      `8087:0a2a Intel Bluetooth`, running kernel `5.4.302` (device had
      auto-updated past the recovery image's 5.4.290). Live dmesg confirms
      `iwlwifi-7265D-29.ucode` loads (op_mode iwlmvm) — the same file as in
      the recovery image and upstream linux-firmware; `cros_config /name`
      → `akali`.
- [ ] Validate AVS audio: speakers, headset jack (DA7219), internal DMIC, HDMI
- [ ] Top-row key remapping on target distro
- [ ] Suspend/resume (s2idle) + battery life check
- [x] Back up stock firmware before Full ROM flash — done, twice, before
      flashing (2026-12-23):
      - Manual dump via `flashrom -p internal -r` — `stock-fw-manual.bin`,
        MD5 `b1dcf2122ec077e630f32b7e2bc01421`
      - firmware-util.sh auto-backup — `stock-firmware-AKALI-20261223.rom`,
        MD5 `e0170472eef5b819bf23c4f932dc867b`
      - Both saved on the FWBACKUP USB stick **and** on the Mac Desktop;
        Desktop copies verified byte-faithful.
      - **Verification** (`scripts/compare-firmware.py`, FMAP-aware diff):
        the two files differ in exactly **SI_ALL (0x0–0x1FFFFF, the Intel
        descriptor + ME region)** and are byte-identical across the entire
        **SI_BIOS (0x200000–0xFFFFFF)** region — RW firmware slots, RW/RW_VPD
        NVRAM, GBB (HWID), RO_VPD, coreboot. All irreplaceable
        device-specific data is captured identically in both.
      - **Why they differ:** the flash descriptor masks host CPU reads of
        SI_ALL; flashrom fills the unreadable region with 0xFF (manual dump,
        with ~369 real descriptor bytes leaked through) or 0x00 (the
        script's flashrom build). The differing 2 MB is board-generic, not
        device-specific.
      - **⚠ Do NOT flash either backup back as-is** — a full-chip write would
        blank SI_ALL and brick the device. To build a complete restorable
        image, splice SI_ALL (first 2 MB) from the recovery image's stock
        firmware (shellball `chromeos-firmwareupdate` → `image-nami.bin`)
        with SI_BIOS (last 14 MB) from either backup. Both ingredients are
        preserved in this repo/downloads.
      - Full ROM flash via MrChromebox `firmware-util.sh` completed
        (flashrom verifies writes); device not yet rebooted at time of
        writing. Expect UEFI (MrChromebox logo / "no bootable device")
        after reboot — ChromeOS on eMMC no longer boots, which is expected.
      - WP-disable on this unit: battery disconnect (verified via
        `crossystem wpsw_cur` / `flashrom -p internal --wp-status`);
        battery still disconnected, device runs on AC only.
- [ ] Build a complete restorable stock image (SI_ALL from recovery
      shellball + SI_BIOS from backup) and store it on the FWBACKUP stick
- [ ] Third USB stick (≥4–8 GB) needed for the distro installer (the 2 GB
      Cruzer Blade is the dedicated backup stick; the other stick crashes
      the device)
- [x] Vendor the public overlay configs (UCM/CRAS/dptf/model.yaml) into this
      repo — done, see `extracted/chromeos-overlay/` + `scripts/fetch-overlay.sh`
- [x] Method 2: mount recovery image ROOT-A (Docker) and extract
      `/lib/firmware` manifest, `/etc/cras`, `/etc/dptf`, UCM, chromeos-config
      yaml — done, see `extracted/recovery-image/` +
      `scripts/extract-recovery.sh`. Key results: drivers 100% built-in
      (zero `.ko`), WiFi/BT = AC7265, no ChromeOS-only firmware needed for
      mainline

## 7. Sources

- Google recovery index: `https://dl.google.com/dl/edgedl/chromeos/recovery/recovery.json`
- ChromiumOS board overlays (public):
  `https://chromium.googlesource.com/chromiumos/overlays/board-overlays/+/main/overlay-nami/`
- MrChromebox scripts + device DB (Full ROM support):
  `https://github.com/MrChromebox/scripts` (`device-db.sh`, README)
- linux-firmware: `https://gitlab.com/kernel-firmware/linux-firmware`
  (`intel/avs/` topologies + `skl`/`cnl` DSP fw, `intel/iwlwifi/iwlwifi-7265D-29.ucode`,
  `intel/ibt-hw-37.8.10-fw-22.50.19.14.f.bseq`)
- alsa-ucm-conf: `https://github.com/alsa-project/alsa-ucm-conf`
  (`ucm2/Intel/avs/avs_da7219/`, `.../avs_max98357a/`)
- Mainline kernel AVS boards: `sound/soc/intel/avs/boards/`
  (`max98357a.c`, `da7219.c`, `dmic.c`) + `board_selection.c`
- Cr50 TPM: `drivers/char/tpm/tpm_tis_spi_cr50.c`, `tpm_tis_i2c_cr50.c`
- Reviews/specs: Digital Trends (Chromebook 13 — non-touch confirmation),
  Android Authority (CB713-1W-56VY: i5-8250U/8GB/64GB), Notebookcheck
  (CB713-1W-57G8: 13.5" 2256×1504)
