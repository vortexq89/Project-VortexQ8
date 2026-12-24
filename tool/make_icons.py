"""Draws the app icon for every system. Needs Pillow: python tool/make_icons.py

The shape is the one in lib/widgets/vortex_mark.dart.
"""

import json
from math import cos, pi, sin
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
WATER = (12, 34, 46, 255)
ACCENT = (94, 211, 198, 255)
SCALE = 4  # Drawn larger, then made smaller for smooth edges


def arm(radius, turn, center):
    outer, inner = [], []
    for i in range(161):
        t = i / 160
        angle = t * 1.35 * pi + turn
        distance = radius * (0.10 + 0.86 * t**0.85)
        half = radius * 0.17 * sin(pi * t**0.8) + radius * 0.01
        for side, points in (
            (min(distance + half, radius), outer),
            (max(distance - half, 0), inner),
        ):
            points.append(
                (center + side * cos(angle), center + side * sin(angle))
            )
    return outer + inner[::-1]


def icon(size, mark=0.62, shape="square", margin=0.0, color=ACCENT):
    """An icon of `size` pixels. `mark` is the share of it that the arms take,
    and `shape` is square, rounded or none."""
    big = size * SCALE
    image = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    edge = big * margin
    if shape == "square":
        draw.rectangle((0, 0, big, big), fill=WATER)
    elif shape == "rounded":
        body = (edge, edge, big - edge - 1, big - edge - 1)
        draw.rounded_rectangle(body, radius=(big - 2 * edge) * 0.225, fill=WATER)
    radius = (big - 2 * edge) * mark / 2
    for i in range(3):
        draw.polygon(arm(radius, i * 2 * pi / 3 - pi / 2, big / 2), fill=color)
    return image.resize((size, size), Image.LANCZOS)


def save(image, path):
    path = ROOT / path
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, optimize=True)


def main():
    res = "android/app/src/main/res"
    for name, scale in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
        save(
            icon(int(48 * scale), 0.68, "rounded"),
            f"{res}/mipmap-{name}/ic_launcher.png",
        )
        save(
            icon(int(108 * scale), 0.44, "none"),
            f"{res}/mipmap-{name}/ic_launcher_foreground.png",
        )

    ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for entry in json.loads((ROOT / ios / "Contents.json").read_text())["images"]:
        points = float(entry["size"].split("x")[0])
        size = round(points * int(entry["scale"][0]))
        # iOS does not accept a transparent icon
        save(icon(size).convert("RGB"), f"{ios}/{entry['filename']}")

    macos = "macos/Runner/Assets.xcassets/AppIcon.appiconset"
    for size in (16, 32, 64, 128, 256, 512, 1024):
        save(
            icon(size, 0.68, "rounded", margin=0 if size < 64 else 0.09),
            f"{macos}/app_icon_{size}.png",
        )

    sizes = (16, 24, 32, 48, 64, 128, 256)
    images = [icon(size, 0.74, "rounded") for size in sizes]
    images[-1].save(
        ROOT / "windows/runner/resources/app_icon.ico",
        sizes=[(size, size) for size in sizes],
        append_images=images[:-1],
    )
    save(icon(256, 0.68, "rounded"), "assets/icon.png")


if __name__ == "__main__":
    main()
