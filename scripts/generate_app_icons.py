#!/usr/bin/env python3
"""Export native icons from assets/logo.png (requires Pillow)."""

from pathlib import Path
import shutil

from PIL import Image, ImageOps


ROOT = Path(__file__).resolve().parent.parent


def square_icon(source, size, content_size=None):
    image = ImageOps.contain(
        source, (content_size or size, content_size or size), Image.Resampling.LANCZOS
    )
    canvas = Image.new('RGBA', (size, size))
    canvas.alpha_composite(image, ((size - image.width) // 2, (size - image.height) // 2))
    return canvas


def main():
    with Image.open(ROOT / 'assets/logo.png') as image:
        logo = image.convert('RGBA')
    square_icon(logo, 512).save(ROOT / 'assets/app_icon.png')
    square_icon(logo, 256).save(ROOT / 'assets/tray_icon.png')
    icon_path = ROOT / 'windows/runner/resources/app_icon.ico'
    square_icon(logo, 256).save(
        icon_path, sizes=[(size, size) for size in (16, 24, 32, 48, 64, 128, 256)]
    )
    shutil.copyfile(icon_path, ROOT / 'assets/tray_icon.ico')

    resources = ROOT / 'android/app/src/main/res'
    for density, size, adaptive_size in (
        ('mdpi', 48, 108),
        ('hdpi', 72, 162),
        ('xhdpi', 96, 216),
        ('xxhdpi', 144, 324),
        ('xxxhdpi', 192, 432),
    ):
        directory = resources / f'mipmap-{density}'
        directory.mkdir(parents=True, exist_ok=True)
        square_icon(logo, size).save(directory / 'ic_launcher.png')
        # Keep the entire logo inside the safe area of adaptive launcher masks.
        square_icon(logo, adaptive_size, round(adaptive_size * 66 / 108)).save(
            directory / 'ic_launcher_foreground.png'
        )
    print('Updated Windows, Linux, Android and tray icons from assets/logo.png')


if __name__ == '__main__':
    main()
