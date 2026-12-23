#!/bin/sh
# Method 2: extract driver-relevant artifacts from the nami recovery image.
#
# Requires: Docker Desktop running (loop-mount needs a Linux kernel).
# Input:  downloads/nami_recovery.bin.zip (see README / docs/RESEARCH.md §1)
# Output: extracted/recovery-image/
#
# Strategy: ROOT-A (partition 3, ext4, dm-verity read-only) is dd-ed out of
# the raw image inside the container (loop-mounting a file on the macOS
# bind-mount is unreliable), then mounted read-only and copied from.
set -e

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IMG_ZIP="$ROOT/downloads/nami_recovery.bin.zip"
IMG="$ROOT/downloads/chromeos_16267.66.0_nami_recovery_stable-channel_NamiMPKeys-v10.bin"
OUT="$ROOT/extracted/recovery-image"

if [ ! -f "$IMG_ZIP" ]; then
  echo "downloading recovery image (~1.78 GB)..."
  mkdir -p "$ROOT/downloads"
  curl -L -C - -o "$IMG_ZIP" \
    'https://dl.google.com/dl/edgedl/chromeos/recovery/chromeos_16267.66.0_nami_recovery_stable-channel_NamiMPKeys-v10.bin.zip'
fi

if [ ! -f "$IMG" ]; then
  echo "unzipping recovery image..."
  (cd "$ROOT/downloads" && unzip -o "$(basename "$IMG_ZIP")")
fi

mkdir -p "$OUT"

echo "starting privileged debian container for ext4 extraction..."
docker run --rm --privileged -v "$ROOT":/work debian:bookworm bash -exc '
  apt-get update -qq
  apt-get install -y -qq util-linux e2fsprogs binutils >/dev/null

  IMG=/work/downloads/chromeos_16267.66.0_nami_recovery_stable-channel_NamiMPKeys-v10.bin
  OUT=/work/extracted/recovery-image

  echo "--- partition table:"
  partx -s "$IMG"

  # ROOT-A = partition 3
  START=$(partx -g -o START --nr 3:3 "$IMG")
  COUNT=$(partx -g -o SECTORS --nr 3:3 "$IMG")
  echo "ROOT-A: start sector $START, $COUNT sectors"

  echo "--- extracting ROOT-A to container /tmp (plain ext4, no dm-verity check)"
  dd if="$IMG" of=/tmp/roota.ext4 bs=512 skip="$START" count="$COUNT" status=none

  mkdir -p /tmp/rootfs
  mount -o ro,loop /tmp/roota.ext4 /tmp/rootfs

  echo "--- kernel / modules tree (expect near-empty: drivers are built-in)"
  ls /tmp/rootfs/lib/modules/ || true
  ls -la /tmp/rootfs/lib/modules/*/ > "$OUT/modules-tree.txt" || true

  echo "--- firmware manifest (paths+sizes, for diff vs upstream linux-firmware)"
  (cd /tmp/rootfs/lib/firmware && find . -type f -printf "%s %p\n" | sort) \
    > "$OUT/firmware-manifest.txt"

  echo "--- copying UCM / CRAS / DPTF / chromeos-config"
  cp -a /tmp/rootfs/usr/share/alsa/ucm "$OUT/ucm" 2>/dev/null || echo "no ucm dir"
  cp -a /tmp/rootfs/etc/cras "$OUT/cras" 2>/dev/null || echo "no /etc/cras"
  cp -a /tmp/rootfs/etc/dptf "$OUT/dptf" 2>/dev/null || echo "no /etc/dptf"
  mkdir -p "$OUT/chromeos-config"
  cp -a /tmp/rootfs/usr/share/chromeos-config/yaml "$OUT/chromeos-config/" 2>/dev/null \
    || echo "no chromeos-config yaml"

  echo "--- kernel release string"
  ls /tmp/rootfs/lib/modules/ > "$OUT/kernel-release.txt" 2>/dev/null || true

  umount /tmp/rootfs
  echo "--- done. artifacts in extracted/recovery-image/"
'
