#!/usr/bin/env python3
"""Generates the arena pixel scene and UI sprites for Wand Painter.

Run from anywhere: python3 generate_arena.py
Colors are ARGB hex values; materials use vanilla wang_color values from data/materials.xml.
Spawn marker colors must match the RegisterSpawnFunction calls in files/biomes/arena.lua.
"""
import os
import struct
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
FILES = os.path.dirname(HERE)

AIR = 0xFF000000
BRICK = 0xFF786C42  # templebrick_static
WOOD = 0xFF413F24  # wood_static
WATER = 0x902F554C  # water

MARK_DUMMY = 0xFF01F0A1
MARK_LANTERN = 0xFF01F0A2
MARK_TORCH = 0xFF01F0A3
MARK_CRATE = 0xFF01F0A4
MARK_CHEST = 0xFF01F0A5
MARK_FOUNTAIN = 0xFF01F0A6
MARK_SHEEP = 0xFF01F0A7
MARK_DUCK = 0xFF01F0A8
MARK_BUILDINGS = 0xFF01F0A9

W, H = 480, 256
WALL = 16
FLOOR_TOP = 232


def write_png(path, w, h, pixels):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            c = pixels[y * w + x]
            raw += bytes(((c >> 16) & 255, (c >> 8) & 255, c & 255, (c >> 24) & 255))

    def chunk(t, data):
        return struct.pack(">I", len(data)) + t + data + struct.pack(">I", zlib.crc32(t + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)


def arena():
    px = [AIR] * (W * H)

    def rect(x0, y0, x1, y1, c):
        for y in range(y0, y1):
            for x in range(x0, x1):
                px[y * W + x] = c

    def mark(x, y, c):
        px[y * W + x] = c

    rect(0, 0, W, WALL, BRICK)
    rect(0, 0, WALL, H, BRICK)
    rect(W - WALL, 0, W, H, BRICK)
    rect(0, FLOOR_TOP, W, H, BRICK)

    rect(40, 150, 140, 156, WOOD)
    rect(340, 150, 440, 156, WOOD)

    # fountain basin
    rect(296, FLOOR_TOP - 10, 300, FLOOR_TOP, BRICK)
    rect(340, FLOOR_TOP - 10, 344, FLOOR_TOP, BRICK)
    rect(300, FLOOR_TOP - 6, 340, FLOOR_TOP, WATER)
    mark(320, FLOOR_TOP - 12, MARK_FOUNTAIN)

    for x in (380, 410, 440):
        mark(x, FLOOR_TOP - 1, MARK_DUMMY)
    mark(390, 149, MARK_DUMMY)

    for x in (120, 240, 360):
        mark(x, WALL + 1, MARK_LANTERN)
    for x in (28, 452):
        mark(x, FLOOR_TOP - 1, MARK_TORCH)

    mark(150, FLOOR_TOP - 6, MARK_CRATE)
    mark(170, FLOOR_TOP - 6, MARK_CRATE)
    mark(110, 149 - 6, MARK_CRATE)
    mark(200, FLOOR_TOP - 4, MARK_CHEST)

    mark(60, FLOOR_TOP - 1, MARK_SHEEP)
    mark(80, 149, MARK_DUCK)
    mark(240, FLOOR_TOP - 1, MARK_BUILDINGS)

    write_png(os.path.join(HERE, "arena.png"), W, H, px)


def ui():
    white = 0xFFFFFFFF
    write_png(os.path.join(FILES, "ui", "pixel.png"), 7, 7, [white] * 49)
    write_png(os.path.join(FILES, "ui", "swatch.png"), 10, 10, [white] * 100)
    checker = []
    for y in range(10):
        for x in range(10):
            checker.append(0xFFFFFFFF if ((x // 5) + (y // 5)) % 2 == 0 else 0xFF808080)
    for i in range(10):
        checker[i * 10 + i] = 0xFFE03030
        checker[i * 10 + 9 - i] = 0xFFE03030
    write_png(os.path.join(FILES, "ui", "eraser.png"), 10, 10, checker)

    material_icons = {
        "grass": (58, 187, 48),
        "soil": (96, 78, 45),
        "wood_loose": (132, 82, 24),
        "rock_loose": (147, 125, 88),
        "coal": (80, 80, 82),
        "gold": (235, 205, 1),
        "oil": (59, 59, 60),
        "sand": (235, 205, 0),
        "water": (47, 110, 150),
    }
    for index, (name, (r, g, b)) in enumerate(material_icons.items()):
        icon = []
        for y in range(12):
            for x in range(12):
                border = x in (0, 11) or y in (0, 11)
                edge = x in (1, 10) or y in (1, 10)
                noise = ((x * 17 + y * 29 + index * 13) % 5) - 2
                scale = 0.72 if border else 0.88 if edge else 1.0
                rr = max(0, min(255, int((r + noise * 8) * scale)))
                gg = max(0, min(255, int((g + noise * 8) * scale)))
                bb = max(0, min(255, int((b + noise * 8) * scale)))
                icon.append((255 << 24) | (rr << 16) | (gg << 8) | bb)
        write_png(os.path.join(FILES, "ui", "material_icons", name + ".png"), 12, 12, icon)


if __name__ == "__main__":
    arena()
    ui()
