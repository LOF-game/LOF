from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageOps


PROJECT_ROOT = Path(__file__).resolve().parents[1]
TILE_ROOT = PROJECT_ROOT / "assets/maps/cloud_arena/tiles"
SOURCE_ROOT = TILE_ROOT / "source_ai"
ATLAS_PATH = PROJECT_ROOT / "assets/maps/cloud_arena/cloud_floor_albedo.png"
OUTPUT_SIZE = 1024
ATLAS_COLUMNS = 3
ATLAS_ROWS = 2
CELL_SIZE = OUTPUT_SIZE // ATLAS_ROWS
BACKGROUND_LUMA_MIN = 145
BACKGROUND_SATURATION_MAX = 36
EDGE_SOFTEN = 0.7
TEXTURE_ROOT = PROJECT_ROOT / "assets/textures/realistic"
TILE_TINTS = {
    "cloud_hex_sky.png": (116, 154, 174),
    "cloud_hex_mint.png": (119, 155, 143),
    "cloud_pent_lavender.png": (145, 134, 160),
    "cloud_pent_peach.png": (178, 143, 116),
    "cloud_quad_mint.png": (99, 139, 118),
    "cloud_quad_coral.png": (169, 119, 105),
}
TILE_SOURCES = [
    ("hex_01.png", ("cloud_hex_sky.png", "cloud_hex_mint.png")),
    ("pentagon_01.png", ("cloud_pent_lavender.png", "cloud_pent_peach.png")),
    ("quadrilateral_01.png", ("cloud_quad_mint.png", "cloud_quad_coral.png")),
]


def remove_connected_background(source: Image.Image) -> Image.Image:
    rgb_source = source.convert("RGB")
    width, height = rgb_source.size
    source_pixels = rgb_source.load()
    background_mask = Image.new("L", rgb_source.size, 128)
    mask_pixels = background_mask.load()
    for pixel_y in range(height):
        for pixel_x in range(width):
            red, green, blue = source_pixels[pixel_x, pixel_y]
            luma = (red + green + blue) // 3
            saturation = max(red, green, blue) - min(red, green, blue)
            if luma >= BACKGROUND_LUMA_MIN and saturation <= BACKGROUND_SATURATION_MAX:
                mask_pixels[pixel_x, pixel_y] = 0
    stride = 8
    seeds = []
    seeds.extend((pixel_x, 0) for pixel_x in range(0, width, stride))
    seeds.extend((pixel_x, height - 1) for pixel_x in range(0, width, stride))
    seeds.extend((0, pixel_y) for pixel_y in range(0, height, stride))
    seeds.extend((width - 1, pixel_y) for pixel_y in range(0, height, stride))
    for seed in seeds:
        if background_mask.getpixel(seed) == 0:
            ImageDraw.floodfill(background_mask, seed, 255, thresh=0)
    alpha = ImageOps.invert(background_mask.point(lambda value: 255 if value == 255 else 0))
    alpha = alpha.filter(ImageFilter.GaussianBlur(EDGE_SOFTEN))
    result = source.convert("RGBA")
    result.putalpha(alpha)
    return result


def _tint_surface(image: Image.Image, texture: Image.Image, tint: tuple[int, int, int]) -> Image.Image:
    tile = image.convert("RGBA")
    alpha = tile.getchannel("A")
    source_luma = ImageOps.autocontrast(ImageOps.grayscale(tile), cutoff=5)
    material = ImageOps.fit(texture.convert("RGB"), tile.size, method=Image.Resampling.LANCZOS)
    gray_material = ImageOps.grayscale(material)
    tint_image = ImageOps.colorize(
        gray_material,
        black=tuple(round(channel * 0.62) for channel in tint),
        white=tuple(min(255, round(channel * 1.34)) for channel in tint),
    )
    relief = ImageOps.colorize(source_luma, black=(216, 216, 216), white=(255, 255, 255))
    tint_image = ImageChops.multiply(tint_image, relief).convert("RGBA")
    tint_image.putalpha(alpha)
    return tint_image


def _tinted_repeat(texture: Image.Image, size: tuple[int, int], tint: tuple[int, int, int]) -> Image.Image:
    gray = ImageOps.grayscale(texture.convert("RGB"))
    source = ImageOps.colorize(
        gray,
        black=tuple(round(channel * 0.78) for channel in tint),
        white=tuple(min(255, round(channel * 1.18)) for channel in tint),
    )
    canvas = Image.new("RGB", size)
    for y in range(0, size[1], source.height):
        for x in range(0, size[0], source.width):
            canvas.paste(source, (x, y))
    return canvas


def contain_tile(image: Image.Image, size: int) -> Image.Image:
    alpha = image.getchannel("A")
    margin = max(24, image.width // 12)
    interior_alpha = alpha.crop((margin, margin, image.width - margin, image.height - margin))
    bounds = interior_alpha.getbbox()
    if bounds is None:
        raise ValueError("Generated tile has no opaque pixels.")
    bounds = (
        bounds[0] + margin,
        bounds[1] + margin,
        bounds[2] + margin,
        bounds[3] + margin,
    )
    tile = image.crop(bounds)
    tile.thumbnail((size, size), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    canvas.alpha_composite(tile, ((size - tile.width) // 2, (size - tile.height) // 2))
    return canvas


def build() -> None:
    ceramic_texture = Image.open(TEXTURE_ROOT / "ceramic_albedo.png").convert("RGB")
    stone_texture = Image.open(TEXTURE_ROOT / "stone_albedo.png").convert("RGB")
    variants = []
    for source_name, output_names in TILE_SOURCES:
        source_path = SOURCE_ROOT / source_name
        isolated = remove_connected_background(Image.open(source_path))
        for output_name in output_names:
            mask = contain_tile(isolated, OUTPUT_SIZE)
            full_tile = _tint_surface(mask, ceramic_texture, TILE_TINTS[output_name])
            output_path = TILE_ROOT / output_name
            full_tile.save(output_path, optimize=True)
            variants.append((output_name, full_tile))
            alpha_histogram = full_tile.getchannel("A").histogram()
            transparent_pixels = sum(alpha_histogram[:8])
            transparent_percent = 100.0 * transparent_pixels / (OUTPUT_SIZE * OUTPUT_SIZE)
            print(f"{output_name}: alpha bounds={full_tile.getchannel('A').getbbox()} transparent={transparent_percent:.1f}%")

    atlas_size = (OUTPUT_SIZE * ATLAS_COLUMNS, CELL_SIZE * ATLAS_ROWS)
    atlas = _tinted_repeat(
        stone_texture,
        atlas_size,
        (151, 166, 174),
    ).convert("RGBA")
    for index, (name, tile) in enumerate(variants):
        column = index % ATLAS_COLUMNS
        row = index // ATLAS_COLUMNS
        bounds = tile.getchannel("A").getbbox()
        cropped = tile.crop(bounds)
        cropped.thumbnail((CELL_SIZE - 42, CELL_SIZE - 42), Image.Resampling.LANCZOS)
        cell = Image.new("RGBA", (CELL_SIZE, CELL_SIZE), (0, 0, 0, 0))
        cell.alpha_composite(
            cropped,
            ((CELL_SIZE - cropped.width) // 2, (CELL_SIZE - cropped.height) // 2),
        )
        atlas.alpha_composite(cell, (column * CELL_SIZE, row * CELL_SIZE))
        print(f"atlas cell {index}: {name}")
    atlas.convert("RGB").save(ATLAS_PATH, optimize=True)
    print(f"atlas: {ATLAS_PATH} {atlas.size}")


if __name__ == "__main__":
    build()
