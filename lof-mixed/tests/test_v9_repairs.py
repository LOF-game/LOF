from pathlib import Path
import re

from invariant_test_utils import read_mp3_info

ROOT = Path(__file__).resolve().parents[1]
ACTIVE = tuple(i for i in range(27) if i != 24)


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def test_exact_duplicate_audit_retains_all_distinct_maps_and_assets():
    gc = read("scripts/game_constants.gd")
    assert "const RETIRED_MAP_IDS: Array[int] = [24]" in gc
    assert "not RETIRED_MAP_IDS.has(map_id)" in gc
    assert "map_is_active(i)" in gc and "maps_for_mode" in gc
    for map_id in ACTIVE:
        p = ROOT / f"assets/maps/map_{map_id}.png"
        assert p.exists() and p.stat().st_size > 8_000


def test_tile_rush_waits_then_drops_each_occupied_tile():
    maps = read("scripts/map_builder.gd")
    tiles = maps.split("static func _build_tiles", 1)[1].split("\n\n##", 1)[0]
    falling = read("scripts/obstacles/falling_tile.gd")
    assert "var n := 4" in tiles and "range(-n, n + 1)" in tiles
    assert "tile.configure" in tiles and "true, 0.55, false" in tiles
    assert '"touch_trigger_falling_tiles": true' in tiles and '"shrinkable": false' in tiles
    assert "stand_trigger_delay" in falling and "_occupant_holds" in falling
    assert "@export var can_fall := true" in falling
    assert "if not can_fall or state != TileState.IDLE:" in falling
    assert "detector.monitoring = can_fall" in falling
    mini = maps.split("static func _build_mini_tiles", 1)[1].split("\n\n##", 1)[0]
    assert ", false)" not in mini and "range(-2, 3)" in mini
    assert "static func _build_vanish_floor" not in maps
    assert "func is_vanish_map" not in read("scripts/round_manager.gd")


def test_spawn_repair_is_host_authoritative_and_resets_owner_client():
    rm = read("scripts/round_manager.gd")
    body = rm.split("func _race_respawn", 1)[1].split("func _race_build_results", 1)[0]
    assert "if not is_host" in body
    assert "_race_respawn_until" in body
    assert "_apply_race_respawn(id, pos)" in body
    assert "_rpc_race_respawn.rpc(id, pos)" in body
    assert '@rpc("authority", "call_remote", "reliable")' in body
    assert "p.respawn(pos)" in body
    player = read("scripts/player_controller.gd")
    assert "_fall_reported = false" in player
    assert "global_position = pos" in player


def test_ambient_air_bubbles_and_hazard_bursts_are_wired():
    arena = read("scripts/arena.gd")
    atmosphere = read("scripts/ambient_atmosphere.gd")
    round_manager = read("scripts/round_manager.gd")
    assert 'preload("res://scripts/ambient_atmosphere.gd")' in arena
    assert "atmosphere.setup(map_info)" in arena
    for marker in ("AirCurrentWisps", "AmbientBubbles", "_wind", "_motes"):
        assert marker in atmosphere
    assert "PRESET_POTATO" in atmosphere
    assert "_wind.emitting = effects and _outdoor and not potato" in atmosphere
    assert "spawn_hazard_burst" in round_manager
    for name in ("wind_loop.mp3", "bubbles_loop.mp3"):
        path = ROOT / "assets/audio/ambience" / name
        assert path.exists() and path.stat().st_size > 50_000
        info = read_mp3_info(path)
        assert info["channels"] == 2
        assert info["sample_rate"] == 22_050


def test_all_picker_descriptions_exist_in_both_languages():
    picker = read("scripts/map_picker.gd")
    locale = read("scripts/locale.gd")
    line = picker.split("const DESC_KEYS :=", 1)[1].splitlines()[0]
    keys = re.findall(r'"(map_[a-z_]+_desc)"', line)
    assert len(keys) == 27
    for key in keys:
        assert locale.count(f'"{key}":') == 2, key


def test_classic_uses_only_active_distinct_stages():
    gm = read("scripts/game_manager.gd")
    assert "0, GameConstants.MODE_RACE" in gm
    stages = gm.split("const CLASSIC_STAGES :=", 1)[1].split("]\n", 1)[0]
    ids = [int(v) for v in re.findall(r'"maps": \[([0-9]+)', stages)]
    assert ids == [0, 23, 25, 1]
    assert not set(ids) & {2, 18, 24}
    assert len(ids) == len(set(ids))
