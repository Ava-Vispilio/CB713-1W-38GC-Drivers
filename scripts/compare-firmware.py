#!/usr/bin/env python3
"""Compare two firmware dumps and map differing ranges to FMAP regions.

Used to verify the two independent backups of the stock ChromeOS firmware
(manual flashrom dump vs firmware-util.sh auto-backup) for the akali/nami
Chromebook. Some regions (MRC cache, NVRAM, event log) legitimately change
between reads, so diffs confined to those are benign. A diff spanning the
RO firmware / GBB / bootblock would be a red flag.

Usage: python3 compare-firmware.py <dump1> <dump2>
"""
import struct
import sys

CHUNK = 4096          # block prefilter size for the byte diff
COALESCE_GAP = 16384  # merge diff ranges separated by <= this many bytes
MAX_BLOCKS = 80       # cap on printed diff blocks


def find_diff_ranges(a, b):
    """Return list of (start, end) inclusive ranges where a and b differ."""
    n = min(len(a), len(b))
    ranges = []
    start = None
    for off in range(0, n, CHUNK):
        ca = a[off:off + CHUNK]
        cb = b[off:off + CHUNK]
        if ca == cb:
            if start is not None:
                ranges.append((start, off - 1))
                start = None
            continue
        for j in range(len(ca)):
            if ca[j] != cb[j]:
                if start is None:
                    start = off + j
            elif start is not None:
                ranges.append((start, off + j - 1))
                start = None
    if start is not None:
        ranges.append((start, n - 1))
    return ranges


def coalesce(ranges, gap):
    merged = []
    for s, e in ranges:
        if merged and s - merged[-1][1] <= gap:
            merged[-1] = (merged[-1][0], e)
        else:
            merged.append((s, e))
    return merged


def parse_fmaps(img):
    """Return validated FMAPs: list of (offset, name, [(off, size, name)]).

    FMAP v1 layout (see ChromiumOS "Firmware Flash Map" docs):
        sig[8], ver_major(u8), ver_minor(u8), base(u64), size(u32),
        name[32], nareas(u16), then nareas * {offset(u32), size(u32),
        name[32], flags(u16)}
    """
    HDR = 56
    AREA = 42
    fmaps = []
    pos = 0
    while True:
        pos = img.find(b'__FMAP__', pos)
        if pos == -1:
            break
        cand = pos
        pos += 1
        try:
            if img[cand + 8] != 1:  # ver_major
                continue
            (nareas,) = struct.unpack_from('<H', img, cand + 54)
            if not 0 < nareas <= 128:
                continue
            name = img[cand + 22:cand + 54].rstrip(b'\0')
            if not all(32 <= c < 127 for c in name):
                continue
            off = cand + HDR
            areas = []
            ok = True
            for _ in range(nareas):
                aoff, asz = struct.unpack_from('<II', img, off)
                aname = img[off + 8:off + 40].rstrip(b'\0')
                if not all(32 <= c < 127 for c in aname):
                    ok = False
                    break
                if aoff + asz > len(img):
                    ok = False
                    break
                areas.append((aoff, asz, aname.decode()))
                off += AREA
            if ok and areas:
                fmaps.append((cand, name.decode(), areas))
        except (struct.error, IndexError):
            continue
    return fmaps


def main():
    if len(sys.argv) != 3:
        sys.exit(f"usage: {sys.argv[0]} <dump1> <dump2>")
    a = open(sys.argv[1], 'rb').read()
    b = open(sys.argv[2], 'rb').read()
    print(f"dump1: {sys.argv[1]} ({len(a)} bytes)")
    print(f"dump2: {sys.argv[2]} ({len(b)} bytes)")

    ranges = find_diff_ranges(a, b)
    if not ranges:
        print("\nIDENTICAL - no differing bytes.")
        return
    total = sum(e - s + 1 for s, e in ranges)
    n = min(len(a), len(b))
    print(f"\ndiffering bytes: {total} of {n} ({100.0 * total / n:.2f}%)")
    print(f"first diff at 0x{ranges[0][0]:08x}, last diff at 0x{ranges[-1][1]:08x}")

    blocks = coalesce(ranges, COALESCE_GAP)
    print(f"raw diff ranges: {len(ranges)}, coalesced (gap<={COALESCE_GAP}): {len(blocks)}\n")
    for s, e in blocks[:MAX_BLOCKS]:
        print(f"  0x{s:08x} - 0x{e:08x}  ({e - s + 1:>8} bytes)")
    if len(blocks) > MAX_BLOCKS:
        print(f"  ... and {len(blocks) - MAX_BLOCKS} more blocks")

    fmaps = parse_fmaps(a)
    if not fmaps:
        print("\nno valid FMAP found in dump1")
        return
    for fm_off, fm_name, areas in fmaps:
        print(f"\nFMAP at 0x{fm_off:x} ('{fm_name}', {len(areas)} areas):")
        for aoff, asz, aname in areas:
            print(f"  {aname:24s} 0x{aoff:08x} - 0x{aoff + asz:08x} ({asz} bytes)")
        print("\ndiff blocks -> regions:")
        for s, e in blocks[:MAX_BLOCKS]:
            hits = [n for o, z, n in areas if s < o + z and e >= o]
            print(f"  0x{s:08x} - 0x{e:08x} -> {', '.join(hits) if hits else 'UNMAPPED'}")


if __name__ == '__main__':
    main()
