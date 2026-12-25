"""Invariants for the cartoon water world and match-timed lighting."""
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
read = lambda rel: (ROOT / rel).read_text(encoding="utf-8")


def _script_files():
    for folder in ("scripts", "scenes", "tools"):
        for path in (ROOT / folder).rglob("*"):
            if path.suffix in (".gd", ".tscn", ".gdshader"):
                yield path


def test_no_lava_or_toxic_assets_remain():
    textures = ROOT / "assets" / "textures" / "realistic"
    names = {p.name for p in textures.glob("*.png")}
    assert not any(n.startswith("lava") for n in names), names
    assert not any(n.startswith("toxic") for n in names), names
    assert not any(n.startswith("basalt") for n in names), names
    assert "water_albedo.png" in names
    assert "ice_albedo.png" in names
    assert "water_bubble.png" in names
    assert "water_splash.png" in names


def test_no_script_mentions_lava_or_toxic():
    for path in _script_files():
        text = path.read_text(encoding="utf-8").lower()
        assert "lava" not in text, path
        assert "toxic" not in text, path
        assert "nuclear" not in text, path


def test_only_one_sky_and_no_night_option():
    settings = read("scripts/settings_manager.gd")
    assert "sky_mode" not in settings
    assert "SKY_MODE" not in settings
    assert "sanitize_sky_mode" not in settings
    menu = read("scripts/settings_menu.gd")
    assert "sky_mode" not in menu
    assert "sky_night" not in menu
    locale = read("scripts/locale.gd")
    assert "sky_night" not in locale
    assert "sky_mode_note" not in locale


def test_no_night_sky_assets():
    sky = ROOT / "assets" / "sky"
    names = {p.name for p in sky.iterdir()}
    assert "puresky_night_1k.hdr" not in names
    assert "puresky_night_1k.png" not in names
    assert "moon.png" not in names
    assert "clouds_night.png" not in names
    assert "preview_night.webp" not in names
    assert "preview_night.png" not in names
    assert "preview_day.webp" not in names
    assert "puresky_day_1k.hdr" not in names
    assert "puresky_day_1k.png" in names
    assert "preview_day.png" in names
    assert not any(n.endswith((".jpg", ".jpeg", ".webp", ".hdr")) for n in names), names


def test_water_floor_is_the_only_death_floor():
    scenery = read("scripts/scenery.gd")
    assert "build_water_floor" in scenery
    assert "build_hazard_floor" not in scenery
    assert "_water_particles" in scenery
    assert "_ice_pillars" in scenery
    assert "HAZARD_SHADER" in scenery
    assert 'var base := "res://assets/textures/realistic/water_"' in scenery
    builder = read("scripts/map_builder.gd")
    assert "build_water_floor" in builder
    assert "HAZARD_BY_MAP" not in builder
    assert "hazard_kind_for" not in builder


def test_day_to_night_uses_half_match_progress():
    controller = read("scripts/time_of_day_controller.gd")
    arena = read("scripts/arena.gd")
    scenery = read("scripts/scenery.gd")
    sky = read("assets/shaders/sky_dual.gdshader")
    water = read("assets/shaders/hazard_surface.gdshader")
    assert "night_weight_for_progress(progress: float)" in controller
    assert "smoothstep(0.50, 0.84" in controller
    assert "update_match_progress(float(round_manager.elapsed)" in arena
    assert "phase_changed.emit(is_day)" in controller
    assert "generated_day_panorama.png" in scenery and "generated_night_panorama.png" in scenery
    assert "use_panorama" in sky and "night_weight" in sky
    assert "water_surfaces" in scenery and "moon_sheen" in water and "night_amount" in water
    assert "_update_arena_lift" not in arena and "ArenaLaunchVFX" not in arena


def main() -> int:
    failures = 0
    for name, func in sorted(globals().items()):
        if name.startswith("test_") and callable(func):
            try:
                func()
                print("PASS:", name.replace("test_", ""))
            except AssertionError as exc:
                failures += 1
                print("FAIL:", name.replace("test_", ""), "->", exc)
    print("%d/6 checks passed" % (6 - failures))
    return 1 if failures else 0


if __name__ == "__main__":
    raise SystemExit(main())
