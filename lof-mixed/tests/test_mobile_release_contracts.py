from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


def test_android_export_has_both_phone_abis_and_network_permissions():
    export = read("export_presets.cfg")
    assert 'name="Android"' in export
    assert "architectures/armeabi-v7a=true" in export
    assert "architectures/arm64-v8a=true" in export
    assert "permissions/internet=true" in export
    assert "permissions/record_audio=true" in export


def test_mobile_renderer_is_compatible_and_touch_is_emulated():
    project = read("project.godot")
    assert 'renderer/rendering_method.mobile="gl_compatibility"' in project
    assert "pointing/emulate_touch_from_mouse=true" in project


def test_gameplay_audio_has_a_live_fallback_when_archive_audio_assets_are_absent():
    audio = read("scripts/audio_manager.gd")
    assert "const BUNDLED_GAME_AUDIO_ENABLED := true" in audio
    assert "const SYNTH_FALLBACK := true" in audio
    assert "const GENERATED_MUSIC := true" in audio
    assert "if SYNTH_FALLBACK:" in audio and "_generate_sfx()" in audio
    assert "_music_thread.start(_music_worker)" in audio
