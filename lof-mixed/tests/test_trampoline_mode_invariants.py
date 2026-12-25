from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CONST = (ROOT / "scripts/game_constants.gd").read_text()
BUILDER = (ROOT / "scripts/map_builder.gd").read_text()
PLAYER = (ROOT / "scripts/player_controller.gd").read_text()
ROUND = (ROOT / "scripts/round_manager.gd").read_text()
LOBBY = (ROOT / "scripts/lobby_manager.gd").read_text()
MENU = (ROOT / "scripts/main_menu.gd").read_text()
LOCALE = (ROOT / "scripts/locale.gd").read_text()
VOICE = (ROOT / "scripts/voice_chat.gd").read_text()
HUD = (ROOT / "scripts/gameplay_hud.gd").read_text()


def test_trampoline_mode_registered():
    assert "const MODE_TRAMPOLINE := 4" in CONST and "const MODE_COUNT := 5" in CONST

def test_five_trampoline_maps_registered_and_built():
    assert all(k in CONST for k in ["map_bounce_dome", "map_neon_springs", "map_candy_cloud", "map_sky_bounce", "map_pinball_bounce"])
    assert all(k in BUILDER for k in ["MAP_BOUNCE_DOME", "MAP_NEON_SPRINGS", "MAP_CANDY_CLOUD", "MAP_SKY_BOUNCE", "MAP_PINBALL_BOUNCE"])

def test_bounce_surface_and_authority():
    assert 'set_meta("bounce_strength"' in BUILDER and 'add_to_group("trampoline_surfaces")' in BUILDER
    assert "not is_multiplayer_authority()" in PLAYER and "MODE_TRAMPOLINE" in PLAYER

def test_trampoline_combat_and_respawn_scoring():
    assert "or mode == GameConstants.MODE_TRAMPOLINE" in ROUND
    body = ROUND[ROUND.index("func is_respawn_score_mode() -> bool:"):ROUND.index("func hider_team() -> int:")]
    assert "mode == GameConstants.MODE_TRAMPOLINE" in body
    assert "if is_respawn_score_mode():\n\t\t_ko_process_pending()" in ROUND
    assert "if not is_respawn_score_mode() or _ko_respawn_at.is_empty()" in ROUND

def test_trampoline_is_timed_and_hud_displays_scores():
    assert "const TRAMPOLINE_DURATION := " in CONST
    assert "if mode == GameConstants.MODE_TRAMPOLINE:\n\t\treturn" in ROUND
    assert "round_manager.is_respawn_score_mode()" in HUD and "%dK / %dF" in HUD

def test_trampoline_available_in_lobby_and_solo_selectors():
    assert '"mode_trampoline"' in LOBBY
    assert "GameConstants.MANUAL_MODES" in MENU and "GameConstants.MODE_LABEL_KEYS" in MENU
    assert "mode_trampoline" in CONST

def test_locales_and_voice_capture_safety():
    assert LOCALE.count('"mode_trampoline"') == 2
    assert "if on and not test_mode" in VOICE and "if monitor and not test_mode" in VOICE
    assert "AudioServer.set_bus_mute(mic_idx, true)" in VOICE
