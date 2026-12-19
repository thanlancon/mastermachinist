#!/usr/bin/env python3
"""Draw the MasterMachinist app icon: a white end mill on #007AFF, no alpha."""

from pathlib import Path
import struct
import zlib

SIZE = 1024
SCALE = 4
BLUE = (0, 122, 255)
WHITE = (255, 255, 255)


def new_canvas(n, color):
    return [list(color) for _ in range(n * n)]


def set_px(buf, n, x, y, color):
    if 0 <= x < n and 0 <= y < n:
        buf[y * n + x] = list(color)


def fill_circle(buf, n, cx, cy, r, color):
    r2 = r * r
    for y in range(int(cy - r - 1), int(cy + r + 2)):
        for x in range(int(cx - r - 1), int(cx + r + 2)):
            if (x - cx) ** 2 + (y - cy) ** 2 <= r2:
                set_px(buf, n, x, y, color)


def fill_rect(buf, n, x0, y0, x1, y1, color):
    for y in range(int(y0), int(y1)):
        for x in range(int(x0), int(x1)):
            set_px(buf, n, x, y, color)


def fill_round_rect(buf, n, x0, y0, x1, y1, r, color):
    fill_rect(buf, n, x0 + r, y0, x1 - r, y1, color)
    fill_rect(buf, n, x0, y0 + r, x1, y1 - r, color)
    fill_circle(buf, n, x0 + r, y0 + r, r, color)
    fill_circle(buf, n, x1 - r, y0 + r, r, color)
    fill_circle(buf, n, x0 + r, y1 - r, r, color)
    fill_circle(buf, n, x1 - r, y1 - r, r, color)


def downsample(src, n, scale):
    out_n = n // scale
    out = []
    for y in range(out_n):
        for x in range(out_n):
            acc = [0, 0, 0]
            count = scale * scale
            for dy in range(scale):
                for dx in range(scale):
                    px = src[(y * scale + dy) * n + (x * scale + dx)]
                    acc[0] += px[0]
                    acc[1] += px[1]
                    acc[2] += px[2]
            out.append((acc[0] // count, acc[1] // count, acc[2] // count))
    return out, out_n


def write_png(path, pixels, n):
    raw = bytearray()
    for y in range(n):
        raw.append(0)
        for x in range(n):
            r, g, b = pixels[y * n + x]
            raw.extend((r, g, b))
    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
    ihdr = struct.pack(">IIBBBBB", n, n, 8, 2, 0, 0, 0)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    Path(path).write_bytes(png)


def draw():
    n = SIZE * SCALE
    s = SCALE
    buf = new_canvas(n, BLUE)

    def X(v):
        return v * s

    # Square-end body. Gullets are cut after the shank so they stay on the flutes.
    fill_round_rect(buf, n, X(386), X(420), X(638), X(870), X(26), WHITE)
    fill_rect(buf, n, X(386), X(780), X(638), X(870), WHITE)

    # Shank, rounded only at the top, overlapping the body.
    fill_round_rect(buf, n, X(452), X(148), X(572), X(500), X(26), WHITE)
    fill_rect(buf, n, X(452), X(220), X(572), X(500), WHITE)
    # Weldon flat: a straight step on the right of the shank.
    fill_rect(buf, n, X(530), X(250), X(572), X(420), BLUE)

    # Helical gullets, three on each side, stopping short of the end.
    for y in (530, 640, 750):
        fill_circle(buf, n, X(386), X(y), X(32), BLUE)
        fill_circle(buf, n, X(638), X(y + 52), X(32), BLUE)
    return downsample(buf, n, SCALE)


def main():
    pixels, n = draw()
    path = Path(__file__).resolve().parents[1] / "App/MasterMachinist/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
    write_png(path, pixels, n)
    # Prove the file is opaque truecolor.
    data = path.read_bytes()
    assert data[25] == 2, data[25]  # color type 2, no alpha
    assert b"tRNS" not in data
    print(f"wrote {path} {n}x{n} color-type 2")


if __name__ == "__main__":
    main()
