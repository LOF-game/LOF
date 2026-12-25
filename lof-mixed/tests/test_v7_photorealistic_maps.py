from pathlib import Path
import struct

ROOT = Path(__file__).resolve().parents[1]
TILES = ROOT / "assets/maps/cloud_arena/tiles"
TILE_IMAGES = (
    "cloud_hex_sky.png",
    "cloud_hex_mint.png",
    "cloud_pent_lavender.png",
    "cloud_pent_peach.png",
    "cloud_quad_mint.png",
    "cloud_quad_coral.png",
)


def read(relative_path: str) -> str:
    return (ROOT / relative_path).read_text(encoding="utf-8")


def png_info(path: Path) -> tuple[int, int, int]:
    data = path.read_bytes()[:26]
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    width, height = struct.unpack(">II", data[16:24])
    return width, height, data[25]


def test_six_transparent_tile_pngs_and_cloud_atlas_exist():
    for tile_name in TILE_IMAGES:
        tile_path = TILES / tile_name
        assert tile_path.exists() and tile_path.stat().st_size > 20_000
        width, height, color_type = png_info(tile_path)
        assert (width, height) == (1024, 1024)
        assert color_type in (3, 6)  # palette+alpha or RGBA
        if color_type == 3:
            assert b"tRNS" in tile_path.read_bytes()
    atlas_path = ROOT / "assets/maps/cloud_arena/cloud_floor_albedo.png"
    width, height, color_type = png_info(atlas_path)
    assert (width, height) == (3072, 1024)
    assert color_type in (2, 3)  # RGB or palette
    assert "mipmaps/generate=true" in (ROOT / "assets/maps/cloud_arena/cloud_floor_albedo.png.import").read_text()


def test_shared_world_surfaces_use_standard_pbr_textures():
    scenery = read("scripts/scenery.gd")
    surface_body = scenery.split("static func surface_mat(", 1)[1].split("\nstatic func ", 1)[0]
    assert "REALISTIC_SURFACES" in scenery
    assert "m.albedo_texture = load(REALISTIC_TEXTURE_ROOT + str(data[0]))" in surface_body
    assert "m.normal_enabled = true" in surface_body
    assert "m.normal_texture = load(REALISTIC_TEXTURE_ROOT + str(data[1]))" in surface_body
    assert "BaseMaterial3D.DIFFUSE_TOON" not in surface_body
    assert "BaseMaterial3D.SPECULAR_TOON" not in surface_body
    assert "static func floor_mat(" in scenery and 'surface_mat("arena_plate"' in scenery


def test_all_maps_keep_their_existing_3d_collision_builders():
    maps = read("scripts/map_builder.gd")
    constants = read("scripts/game_constants.gd")
    assert "CollisionShape3D.new()" in maps and "_batch_meshes(arena)" in maps
    assert "const MAP_HOT_TILE := 26" in maps
    assert '"map_hot_tile"' in constants
    assert "const RETIRED_MAP_IDS: Array[int] = [24]" in constants
    assert "hot_tile_center" in maps and "midmatch_lift_height" not in maps


def test_pbr_materials_and_multilingual_rocket_powerup_rules_are_wired():
    powerups = read("scripts/powerups.gd")
    player = read("scripts/player_controller.gd")
    round_manager = read("scripts/round_manager.gd")
    locale = read("scripts/locale.gd")
    assert '"pu_rocket"' in powerups and "ROCKET_TYPE := 5" in powerups
    assert "ROCKET_PU := 5" in player and "velocity.y = maxf(velocity.y, 14.0)" in player
    assert "_hot_tile_tick(delta)" in round_manager and "powerups.grant_rocket(next_owner)" in round_manager
    for key in ("pu_rocket", "map_hot_tile_desc", "hot_tile_contested"):
        assert locale.count(f'"{key}":') == 2
    assert "arena_lift_start" not in locale
    assert "_update_arena_lift" not in read("scripts/arena.gd")
