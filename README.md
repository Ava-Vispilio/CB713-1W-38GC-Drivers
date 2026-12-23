# CB713-1W-38GC Drivers

Research and artifacts for running Linux with a full driver complement on the
**Acer Chromebook 13 (CB713-1W-38GC)**.

## Key findings (short version)

| Item | Value |
|---|---|
| ChromeOS HWID | `AKALI` (board `akali`, baseboard `nami`) |
| SoC | Intel Kaby Lake-R (i5-8250U), UHD Graphics 620 |
| ChromeOS kernel | 5.4 (everything built-in — drivers are **not** transplantable modules) |
| Audio | DA7219 headset codec + MAX98357A speaker amp + DMIC |
| WiFi/BT | Intel Wireless-AC 7265 (confirmed 3×: recovery image, overlay, live `lspci`/`lsusb` in dev mode) |
| Touchscreen | None (clamshell; confirmed — no touch firmware ships for akali; the Spin `1WN` has touch) |
| Fingerprint reader | None (this SKU) |

**Bottom line:** every piece of hardware in this laptop is supported by the
**mainline kernel (6.x) + `linux-firmware` + `alsa-ucm-conf`** — including audio
(via the Intel AVS driver), which is the usual Chromebook pain point. There are
no proprietary out-of-tree ChromeOS drivers that need to be "extracted" to get a
full driver complement — the recovery image confirms this literally: its
`/lib/modules` contains **zero `.ko` files**. The extraction methods in
[docs/RESEARCH.md](docs/RESEARCH.md) are therefore mainly useful for **hardware
inventory verification** (WiFi/BT module: confirmed AC7265) and for vendoring
reference configs (audio UCM, thermal policy).

**Recommended path:** MrChromebox Full ROM UEFI firmware (nami is supported) +
any current distro with kernel ≥ 6.1. See
[docs/RESEARCH.md](docs/RESEARCH.md) for the full analysis, the three proposed
extraction methods compared with concrete commands, and open items.

## Repository layout

- [docs/RESEARCH.md](docs/RESEARCH.md) — full research: device identification,
  hardware inventory with mainline driver status, boot options, extraction
  method comparison, recommendation, sources.
- `extracted/chromeos-overlay/` — **Method 3 output (complete)**: akali's
  public ChromiumOS configs — mainline AVS audio UCM2 (`audio-latest/`),
  ChromeOS 5.4 UCM/CRAS (`audio-5_4/`), Bluetooth `main.conf`, `dptf.dv`
  thermal policy, `model.yaml` + audio install maps. BSD-licensed
  (ChromiumOS).
- `extracted/recovery-image/` — **Method 2 output (complete)**: artifacts from
  the nami recovery image ROOT-A — akali UCM (`ucm/kblda7219max.akali/`),
  CRAS + DPTF configs for all nami models, chromeos-config YAML (incl.
  private model DB), kernel/modules proof (built-in only), and the full
  `/lib/firmware` manifest.
- `scripts/fetch-overlay.sh` — re-runnable fetcher for the overlay configs
  from chromium.googlesource.com.
- `scripts/extract-recovery.sh` — recovery-image download → ROOT-A mount
  (Docker) → artifact extraction.
- `downloads/` — gitignored; recovery image lands here for Method 2.
