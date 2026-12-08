"""Generate FinMate brand assets from the master artwork.

Usage: python tool/generate_brand_assets.py

Source: assets/images/IMG_0597.jpg
Outputs:
  assets/images/logo.png             square master, trimmed (in-app/splash)
  assets/images/logo_icon.png        rounded app-icon card
  assets/images/logo_foreground.png  full-bleed art for Android adaptive icons
  assets/images/logo_splash.png      compact rounded card for Android 12 splash
  assets/images/logo.jpg             flattened copy of the master

The artwork uses a soft studio background, so the background is kept (and
matched between layers) instead of cut out. That avoids white fringing around
the dark outlines on dark backgrounds.

Requires Pillow (dev-only): pip install pillow
"""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
IMAGES = ROOT / "assets" / "images"
SOURCE = IMAGES / "IMG_0597.jpg"
SIZE = 1024


def _backdrop(img: Image.Image) -> tuple[int, int, int]:
    """Sample the uniform studio background from the top-left corner."""
    return img.getpixel((2, 2))  # type: ignore[return-value]


def _content_box(img: Image.Image, bg: tuple[int, int, int]) -> tuple[int, int, int, int]:
    diff = ImageChops.difference(img, Image.new("RGB", img.size, bg))
    r, g, b = diff.split()
    dist = ImageChops.lighter(ImageChops.lighter(r, g), b)
    mask = dist.point(lambda v: 255 if v > 40 else 0)
    box = mask.getbbox()
    if not box:
        raise SystemExit("Artwork appears empty.")
    return box


def _square(img: Image.Image, box: tuple[int, int, int, int],
            bg: tuple[int, int, int], margin_ratio: float,
            canvas: int = SIZE) -> Image.Image:
    """Crop to the art, then centre it on a square with a matching backdrop."""
    art = img.crop(box)
    target = int(canvas * (1 - 2 * margin_ratio))
    scale = min(target / art.width, target / art.height)
    art = art.resize(
        (max(1, round(art.width * scale)), max(1, round(art.height * scale))),
        Image.LANCZOS,
    )
    out = Image.new("RGB", (canvas, canvas), bg)
    out.paste(art, ((canvas - art.width) // 2, (canvas - art.height) // 2))
    return out


def _rounded_card(img: Image.Image, box: tuple[int, int, int, int],
                  bg: tuple[int, int, int], canvas: int = SIZE) -> Image.Image:
    """Rounded-square icon with transparent corners, filled with the backdrop."""
    card = _square(img, box, bg, margin_ratio=0.04, canvas=canvas).convert("RGBA")
    mask = Image.new("L", (canvas, canvas), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, canvas - 1, canvas - 1), radius=int(canvas * 0.22), fill=255)
    card.putalpha(mask)
    return card


def main() -> None:
    if not SOURCE.exists():
        raise SystemExit(f"Source artwork not found: {SOURCE}")

    img = Image.open(SOURCE).convert("RGB")
    bg = _backdrop(img)
    box = _content_box(img, bg)

    master = _square(img, box, bg, margin_ratio=0.04)
    master.save(IMAGES / "logo.png")
    master.save(IMAGES / "logo.jpg", quality=92)

    # Android adaptive icons crop the outer area; the inset in ic_launcher.xml
    # keeps the art inside the safe zone.
    _square(img, box, bg, margin_ratio=0.02).save(
        IMAGES / "logo_foreground.png")

    icon = _rounded_card(img, box, bg)
    icon.save(IMAGES / "logo_icon.png")

    # Android 12 splash masks the icon with a circle: shrink the card so the
    # wallet stays inside the 192dp safe zone of the 288dp icon.
    splash = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    small = icon.resize((int(SIZE * 0.72), int(SIZE * 0.72)), Image.LANCZOS)
    splash.alpha_composite(small, ((SIZE - small.width) // 2,
                                   (SIZE - small.height) // 2))
    splash.save(IMAGES / "logo_splash.png")

    print("Wrote logo.png, logo.jpg, logo_foreground.png, logo_icon.png, "
          "logo_splash.png")


if __name__ == "__main__":
    main()
