#!/usr/bin/env python3
"""Generate the three in-game map texture tiers from the original PBR art.

High uses the original PNGs in assets/textures/realistic/.
Medium uses half resolution + half colour quality in realistic/medium/.
Potato and Low use quarter resolution + quarter colour quality in realistic/low/.

Only map / arena surface textures are tiered; UI, character, icon and rank art
is untouched. Re-run this script whenever the original map textures change:
    python3 tools/generate_map_texture_tiers.py
"""
from pathlib import Path
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parents[1] / "assets" / "textures" / "realistic"
TIERS = (
    ("low", 0.25, 8),     # quarter resolution + quarter colour quality (POTATO / LOW)
    ("medium", 0.50, 4),  # half resolution + half colour quality (MED only)
)


def quantize(image: Image.Image, step: int, normal_map: bool) -> Image.Image:
    """Lower per-channel colour precision while keeping alpha and normals sane."""
    step = max(1, step // 2) if normal_map else step
    has_alpha = "A" in image.getbands()
    image = image.convert("RGBA" if has_alpha else "RGB")
    channels = list(image.split())
    out = []
    for i, ch in enumerate(channels):
        if i == 3:  # alpha keeps full precision
            out.append(ch)
        else:
            out.append(ch.point(lambda v, s=step: min(255, round(v / s) * s)))
    return Image.merge(image.mode, out)


def main() -> None:
    originals = sorted(p for p in ROOT.glob("*.png") if p.is_file())
    if not originals:
        raise SystemExit(f"No source map textures found in {ROOT}")
    count = 0
    for src in originals:
        with Image.open(src) as im:
            w, h = im.size
            is_normal = "normal" in src.stem
            for name, scale, step in TIERS:
                target = ROOT / name / src.name
                target.parent.mkdir(parents=True, exist_ok=True)
                size = (max(2, round(w * scale)), max(2, round(h * scale)))
                resized = im.convert("RGBA" if "A" in im.getbands() else "RGB")
                resized = resized.resize(size, Image.Resampling.BILINEAR)
                if scale < 1.0:
                    resized = resized.filter(ImageFilter.GaussianBlur(radius=0.6 if scale <= 0.25 else 0.3))
                resized = quantize(resized, step, is_normal)
                resized.save(target, format="PNG", optimize=True)
                count += 1
    print(f"Generated {count} tiered map textures from {len(originals)} originals")


if __name__ == "__main__":
    main()
