from __future__ import annotations

import hashlib
from pathlib import Path

from invariant_test_utils import read_mp3_info

ROOT = Path(__file__).resolve().parents[1]


def read(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def test_v92_version_and_restored_cartoon_mobile_art_are_exact():
    # Historical art invariants remain exact while release metadata advances.
    assert 'config/version="9.8.0"' in read("project.godot")
    expected = {
        "dash.png": "ddd7a52db162908da17a38ab0f09fbaac8c6b0b0d94157509a05c890f74760ef",
        "joystick.png": "deee098ce727c775df9940d83530e1d2b60bb018a11d250f7e3e1edc54be1bd8",
        "joystick_bg.png": "ac01d63b3769af8b51e07b6fe4b0ed06d1f62f5e7dcc140255125b28ce8db3e9",
        "grab.png": "b97752f6dd1640411ff008876a037b53bcec462ad252eb9288de21e11aae00e2",
        "jump.png": "989839fcaa0af98d7a06a1865ce9dca1ef1fa52544b7c55d9cb8cbebb770ff9a",
        "punch.png": "a5f478c1ef098ebf2bb0e2851d24891e9ea3b2aed1047957de39f2a53bf45668",
        "pause_1.png": "8bcfeea8bcdd99aaaaa8a953b02bd3a1b00f62144b3449ea8466b0beb14cd525",
        "pause_2.png": "e38db2fb9d1c8094a0b202629529532429c73d38b4dc475d221b14ffdb8d75a5",
        "music_1.png": "7c48f15410592ae85864396085a688efed857a0ccb70ede04177bf82630615f9",
        "music_2.png": "d2b5fee35fc8a38611fc82fab0013a9ea9f1b10657b712c9ac51b9fcc38dd267",
    }
    art = ROOT / "assets" / "ui" / "gameplay"
    for name, digest in expected.items():
        assert hashlib.sha256((art / name).read_bytes()).hexdigest() == digest, name


def test_each_mobile_control_has_independent_persistent_position_and_scale():
    settings = read("scripts/settings_manager.gd")
    touch = read("scripts/touch_controls.gd")
    for control in ("joy", "jump", "punch", "grab", "dash"):
        for suffix in ("x", "y", "s"):
            assert f'"ctl_{control}_{suffix}"' in settings
        assert f'_ov_center("{control}"' in touch
    assert 'SettingsManager.set_setting("ctl_%s_x" % control_name' in touch
    assert 'SettingsManager.set_setting("ctl_%s_y" % control_name' in touch
    assert "shared group offset" in touch
    assert "_clamp_control_center" in touch and "MobileUX.safe_insets" in touch


def test_gameplay_captures_one_control_and_layout_editing_is_explicit():
    touch = read("scripts/touch_controls.gd")
    editor = read("scripts/controls_editor.gd")
    began = touch.split("func _touch_began", 1)[1].split("\n\nfunc ", 1)[0]
    moved = touch.split("func _touch_moved", 1)[1].split("\n\nfunc ", 1)[0]
    assert "_begin_reposition_candidate" not in began
    assert "_update_reposition_gesture" not in moved
    assert "Gameplay owns the touch until release" in touch
    assert "edit_mode = true" in editor
    assert "_independent_center_for" in touch
    assert "Only this control's two keys are written" in touch
    assert "SettingsManager.save_settings()" in editor


def test_old_audio_files_are_gone_and_original_replacement_manifest_is_valid():
    audio = ROOT / "assets" / "audio"
    assert not (audio / "voice").exists()
    assert not list(audio.rglob("*.wav"))
    assert not list(audio.rglob("*.ogg"))
    mp3s = sorted(audio.rglob("*.mp3"))
    assert len(mp3s) == 25
    manifest = read("assets/audio/ORIGINAL_AUDIO_MANIFEST.txt")
    assert "No recording, sample pack, speech model" in manifest
    for path in mp3s:
        digest = hashlib.sha256(path.read_bytes()).hexdigest()
        assert f"{digest}  {path.relative_to(audio).as_posix()}" in manifest


def test_original_audio_formats_and_music_layers_are_mobile_safe_and_aligned():
    audio = ROOT / "assets" / "audio"
    sfx = sorted((audio / "original_sfx").glob("*.mp3"))
    assert len(sfx) == 20
    for path in sfx:
        info = read_mp3_info(path)
        assert info["channels"] == 1
        assert info["sample_rate"] == 44_100
        assert info["duration"] > 0.045
    layer_frames = []
    for name in ("music.mp3", "music_pulse.mp3", "music_chaos.mp3"):
        info = read_mp3_info(audio / name)
        assert info["channels"] == 2
        assert info["sample_rate"] == 22_050
        layer_frames.append(info["frames"])
    assert len(set(layer_frames)) == 1
    manager = read("scripts/audio_manager.gd")
    assert 'RECORDED_SFX_DIR := "res://assets/audio/original_sfx/"' in manager
    assert 'const RECORDED_SFX_EXTS := ["mp3", "ogg", "wav"]' in manager
    assert 'for suffix in ["music_pulse", "music_chaos"]' in manager
    assert "_load_loop_stream" in manager and "LOOP_FORWARD" in manager
    assert "AudioStreamMP3" in manager
    assert "_recorded_sfx_play" in manager


def test_original_audio_is_reproducible_from_shipped_generator():
    generator = read("tools/generate_original_audio.py")
    assert "RNG = np.random.default_rng(92026)" in generator
    assert "shutil.rmtree(OUT)" in generator
    assert "make_sfx" in generator and "make_music_layers" in generator and "make_ambience" in generator
    assert "libmp3lame" in generator and "-q:a" in generator
    assert 'OUT.rglob("*.mp3")' in generator
