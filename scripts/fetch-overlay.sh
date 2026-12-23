#!/bin/sh
# Method 3: fetch akali (Acer CB713-1W / CB713-1WN) board configs from the
# public ChromiumOS board-overlays gitiles mirror.
#
# Source tree:
#   https://chromium.googlesource.com/chromiumos/overlays/board-overlays/+/main/overlay-nami/chromeos-base/chromeos-bsp-nami/files/akali/
#
# Gitiles serves file blobs base64-encoded via ?format=TEXT; we decode on arrival.
set -e

BASE='https://chromium.googlesource.com/chromiumos/overlays/board-overlays/+/main/overlay-nami/chromeos-base/chromeos-bsp-nami/files/akali'
DEST="$(cd "$(dirname "$0")/.." && pwd)/extracted/chromeos-overlay/akali"

FILES='
audio-5_4/cras-config/dsp.ini
audio-5_4/cras-config/kblda7219max
audio-5_4/ucm-config/HiFi.conf
audio-5_4/ucm-config/kblda7219max.conf
audio-latest/cras-config/avs_da7219
audio-latest/cras-config/avs_max98357a
audio-latest/cras-config/board.ini
audio-latest/cras-config/dsp.ini
audio-latest/ucm-config/avs_da7219/HiFi.conf
audio-latest/ucm-config/avs_da7219/avs_da7219.conf
audio-latest/ucm-config/avs_dmic/HiFi.conf
audio-latest/ucm-config/avs_dmic/avs_dmic.conf
audio-latest/ucm-config/avs_max98357a/HiFi.conf
audio-latest/ucm-config/avs_max98357a/avs_max98357a.conf
audio-latest/ucm-config/hdaudioB0D2/HiFi.conf
audio-latest/ucm-config/hdaudioB0D2/hdaudioB0D2.conf
bluetooth/main.conf
dptf.dv
'

for f in $FILES; do
  mkdir -p "$DEST/$(dirname "$f")"
  curl -sf "${BASE}/${f}?format=TEXT" | base64 -D > "$DEST/$f"
  echo "fetched  $f"
done

echo "done -> $DEST"
