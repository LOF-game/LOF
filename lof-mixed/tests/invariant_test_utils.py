"""Helpers shared by source-level invariant checks.

Each check module remains directly executable and is also collectable by pytest.
"""
from pathlib import Path
import re


MP3_BITRATES_V1_L3 = (0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0)
MP3_BITRATES_V2_L3 = (0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0)
MP3_SAMPLE_RATES = {3: (44100, 48000, 32000), 2: (22050, 24000, 16000), 0: (11025, 12000, 8000)}


def read_mp3_info(path) -> dict:
    """Parse MPEG Layer III frames in pure Python (no ffmpeg needed in tests).

    Returns frame count, sample rate, channel count and raw frame duration.
    Raises ValueError if any byte is not part of a valid MP3 frame.
    """
    data = Path(path).read_bytes()
    pos = 0
    if data[:3] == b"ID3":
        size = (
            ((data[6] & 0x7F) << 21)
            | ((data[7] & 0x7F) << 14)
            | ((data[8] & 0x7F) << 7)
            | (data[9] & 0x7F)
        )
        pos = 10 + size
    frames = 0
    samples = 0
    sample_rate = channels = None
    while pos + 4 <= len(data):
        b0, b1, b2, b3 = data[pos:pos + 4]
        if b0 != 0xFF or (b1 & 0xE0) != 0xE0:
            break
        version = (b1 >> 3) & 0x03
        layer = (b1 >> 1) & 0x03
        bitrate_index = (b2 >> 4) & 0x0F
        rate_index = (b2 >> 2) & 0x03
        padding = (b2 >> 1) & 0x01
        mode = (b3 >> 6) & 0x03
        if layer != 0x01 or version not in MP3_SAMPLE_RATES or rate_index == 3:
            raise ValueError(f"Unsupported MP3 frame in {path}")
        bitrate = (MP3_BITRATES_V1_L3 if version == 3 else MP3_BITRATES_V2_L3)[bitrate_index]
        if bitrate == 0:
            raise ValueError(f"Free-format MP3 frame in {path}")
        sample_rate = MP3_SAMPLE_RATES[version][rate_index]
        channels = 1 if mode == 3 else 2
        frame_length = ((144 if version == 3 else 72) * bitrate * 1000 // sample_rate) + padding
        frames += 1
        samples += 1152 if version == 3 else 576
        pos += frame_length
    if frames == 0 or pos != len(data):
        raise ValueError(f"Invalid or truncated MP3: {path}")
    return {
        "frames": frames,
        "sample_rate": sample_rate,
        "channels": channels,
        "duration": samples / sample_rate,
    }


def _items(checks):
    return list(checks.items()) if isinstance(checks, dict) else list(checks)


def register_checks(namespace, checks):
    """Expose every named invariant as an individual pytest test function."""
    for index, (name, passed) in enumerate(_items(checks)):
        slug = re.sub(r"[^a-z0-9]+", "_", name.lower()).strip("_")
        test_name = f"test_invariant_{index:02d}_{slug or 'unnamed'}"

        def _test(check_name=name, result=bool(passed)):
            assert result, check_name

        _test.__doc__ = name
        namespace[test_name] = _test


def run_checks(checks):
    """Print the familiar CLI report and return a process exit code."""
    items = _items(checks)
    failed = [name for name, passed in items if not passed]
    for name, passed in items:
        print(f"{'PASS' if passed else 'FAIL'}: {name}")
    print(f"{len(items) - len(failed)}/{len(items)} checks passed")
    return 1 if failed else 0
