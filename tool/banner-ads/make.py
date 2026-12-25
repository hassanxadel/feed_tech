"""Renders tool/banner-ads/activate.html to the home banner images, at 2x and 3x of 656 x 341.

  python tool/banner-ads/make.py      (from the repository root; needs Edge or Chrome, and Pillow)

Writes web/banners/activate@2x.webp and @3x.webp (hosted with the other banners, under 200 KB each) and PNG copies
next to this script.
"""
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
WIDTH, HEIGHT = 656, 341
BROWSERS = [
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Google\Chrome\Application\chrome.exe",
    "msedge", "google-chrome", "chromium",
]


def browser():
    for b in BROWSERS:
        if Path(b).exists() or shutil.which(b):
            return b
    sys.exit("No Edge or Chrome found")


def render(scale, out):
    with tempfile.TemporaryDirectory() as profile:
        subprocess.run([browser(), "--headless=new", "--disable-gpu", "--hide-scrollbars", f"--user-data-dir={profile}",
                        f"--window-size={WIDTH},{HEIGHT}", f"--force-device-scale-factor={scale}",
                        "--virtual-time-budget=10000", f"--screenshot={out}", (HERE / "activate.html").as_uri()],
                       check=True, capture_output=True)
    im = Image.open(out).convert("RGB")
    size = (WIDTH * scale, HEIGHT * scale)
    assert im.size[0] >= size[0] and im.size[1] >= size[1], f"{out}: {im.size}, expected {size}"
    return im.crop((0, 0, *size))


def main():
    for scale in (2, 3):
        png = HERE / f"activate@{scale}x.png"
        im = render(scale, png)
        im.save(png, optimize=True)
        webp = ROOT / "web" / "banners" / f"activate@{scale}x.webp"
        for quality in (86, 80, 74, 68):
            im.save(webp, "WEBP", quality=quality, method=6)
            if webp.stat().st_size < 200_000:
                break
        assert webp.stat().st_size < 200_000, f"{webp} is {webp.stat().st_size} bytes"
        print(f"{webp.relative_to(ROOT)}: {im.size[0]}x{im.size[1]}, {webp.stat().st_size // 1024} KB (quality {quality})")


if __name__ == "__main__":
    main()
