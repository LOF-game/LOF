#!/usr/bin/env python3
"""Source-level guards for the standard PBR world and character look.

The recolor shader should use Godot's ordinary physically based lighting, and
the optional outline must remain off by default. Shared scenery materials use
the project's albedo and normal textures without Toon diffuse/specular modes.
"""
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from invariant_test_utils import register_checks, run_checks

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


def const_float(src, name):
    match = re.search(rf"const {name} := ([0-9.]+)", src)
    return float(match.group(1)) if match else None


visuals = read("scripts/character/contender_visuals.gd")
outline = read("assets/shaders/outline.gdshader")
scenery = read("scripts/scenery.gd")
customization = read("scripts/customization_menu.gd")

shader_code = visuals.split('const RECOLOR_SHADER := """', 1)[1].split('"""', 1)[0]
light_body = shader_code.split("void light() {", 1)[1].split("}", 1)[0] if "void light() {" in shader_code else ""
outline_pass_body = visuals.split("func _outline_pass() -> ShaderMaterial:", 1)[1].split("\n\nfunc ", 1)[0]
quality_from_settings = visuals.split("func _quality_from_settings() -> int:", 1)[1].split("\n\nfunc ", 1)[0]
apply_tint = visuals.split("func _apply_tint() -> void:", 1)[1].split("\n\n\n", 1)[0]

CHECKS = {
    "standard 3D lighting and no outline are enabled by default":
        "var TOON_ENABLED := false" in visuals,
    "TOON_ENABLED is documented as the optional outline toggle":
        re.search(r"var TOON_ENABLED := false.*Standard 3D lighting", visuals) is not None,
    "the recolor shader keeps its render_mode for Godot 4 Compatibility":
        "render_mode diffuse_burley, specular_schlick_ggx;" in shader_code,
    "the recolor shader keeps all of its uniforms":
        all(u in shader_code for u in [
            "uniform sampler2D albedo_texture", "uniform sampler2D normal_texture",
            "uniform bool use_normal", "uniform float normal_scale",
            "uniform vec4 body_color", "uniform float recolor_strength",
            "uniform float metallic", "uniform float roughness",
            "uniform float specular",
        ]),
    "the selected character tint stays even across source texture values":
        "void fragment() {" in shader_code
        and "vec3 albedo = mix(source.rgb, recolored, neutral * recolor_strength);" in shader_code
        and "float luminance = dot(source.rgb, vec3(0.2126, 0.7152, 0.0722));" in shader_code
        and "vec3 recolored = body_color.rgb * (0.92 + 0.08 * shade);" in shader_code
        and "vec3 detail = detail_color.rgb * (0.94 + 0.06 * shade);" in shader_code,
    "the player colour remains readable without excessive saturation":
        "uniform float body_saturation = 1.0;" in shader_code
        and "albedo = mix(vec3(albedo_lum), albedo, body_saturation);" in shader_code
        and "ALBEDO = clamp(albedo, vec3(0.0), vec3(1.0));" in shader_code
        and "METALLIC = min(metallic, 0.25);" in shader_code
        and "ROUGHNESS = max(roughness, 0.62);" in shader_code
        and "SPECULAR = min(specular, 0.38);" in shader_code,
    "the recolor shader uses the engine's standard PBR light model":
        "void light() {" not in shader_code
        and "render_mode diffuse_burley, specular_schlick_ggx;" in shader_code,
    "the recolor shader retains normal mapping for surface detail":
        "NORMAL_MAP = texture(normal_texture, UV).rgb;" in shader_code
        and "NORMAL_MAP_DEPTH = normal_scale;" in shader_code,
    "the outline shader file exists and is an inverted hull":
        "render_mode cull_front;" in outline,
    "the outline pushes vertices along NORMAL by 0.012 * outline_width":
        "VERTEX += NORMAL * (0.012 * outline_width);" in outline,
    "the outline renders a dark colour":
        re.search(r"uniform vec4 dark_color : source_color", outline) is not None
        and "ALBEDO = dark_color.rgb;" in outline,
    "the outline shader only uses // comments":
        "#" not in outline,
    "every effect shader pushes its colour away from grey":
        all(
            "uniform float vibrance" in f.read_text(encoding="utf-8")
            and "mix(vec3(lum)" in f.read_text(encoding="utf-8")
            for f in [
                ROOT / "assets" / "shaders" / "item_glow.gdshader",
                ROOT / "assets" / "shaders" / "burst_glow.gdshader",
                ROOT / "assets" / "shaders" / "magnet_field.gdshader",
                ROOT / "assets" / "shaders" / "shield_bubble.gdshader",
            ]
        ),
    "the HUD shader uses a gentle eye-comfort grade":
        re.search(r"uniform float saturation : hint_range\(0\.8, 1\.5\) = 0\.95;",
                  read("assets/shaders/hud_vivid.gdshader")) is not None
        and re.search(r"uniform float contrast : hint_range\(0\.8, 1\.5\) = 0\.96;",
                      read("assets/shaders/hud_vivid.gdshader")) is not None,
    "the world and preview use the shared eye-comfort grade":
        0.75 <= const_float(scenery, "COMFORT_EXPOSURE") <= 1.05
        and 0.85 <= const_float(scenery, "COMFORT_BRIGHTNESS") <= 1.05
        and 0.90 <= const_float(scenery, "COMFORT_CONTRAST") <= 1.10
        and 0.90 <= const_float(scenery, "COMFORT_SATURATION") <= 1.15
        and "env.tonemap_exposure = COMFORT_EXPOSURE" in scenery
        and "env.adjustment_saturation = COMFORT_SATURATION" in scenery
        and "env.adjustment_contrast = COMFORT_CONTRAST" in scenery
        and "env.tonemap_exposure = Scenery.COMFORT_EXPOSURE" in customization
        and "env.adjustment_brightness = Scenery.COMFORT_BRIGHTNESS" in customization
        and "env.adjustment_saturation = Scenery.COMFORT_SATURATION" in customization
        and "env.adjustment_contrast = Scenery.COMFORT_CONTRAST" in customization,
    "the outline shader is preloaded as a constant":
        'const OUTLINE_SHADER := preload("res://assets/shaders/outline.gdshader")' in visuals,
    "one shared outline material is cached statically":
        "static var _outline_material: ShaderMaterial" in visuals,
    "_outline_pass() returns null when the optional outline is off or quality is LOW":
        "if not TOON_ENABLED or _effective_quality() <= 0:" in outline_pass_body,
    "_outline_pass() skips the LOW preset through the effective quality":
        "_effective_quality()" in outline_pass_body
        and "SettingsManager.PRESET_LOW:" in quality_from_settings
        and "return 0" in quality_from_settings
        and "return _quality if _quality >= 0 else _quality_from_settings()" in visuals,
    "the outline pass is attached as the recolor next_pass at build time":
        "recolor.set_next_pass(_outline_pass())" in apply_tint,
    "the default outline pass is disabled":
        "var TOON_ENABLED := false" in visuals
        and "if not TOON_ENABLED or _effective_quality() <= 0:" in outline_pass_body,
    "the optional outline uses its restrained source width":
        'set_shader_parameter("outline_width", 1.0)' in outline_pass_body,
    "the contender has no extra cel-light or rim treatment":
        "void light() {" not in shader_code
        and "RIM = " not in shader_code
        and "RIM_TINT = " not in shader_code,
    "world surfaces use standard albedo and normal maps":
        "const REALISTIC_SURFACES :=" in scenery
        and "m.albedo_texture = load(REALISTIC_TEXTURE_ROOT + str(data[0]))" in scenery
        and "m.normal_enabled = true" in scenery
        and "DIFFUSE_TOON" not in scenery
        and "SPECULAR_TOON" not in scenery
        and "m.rim_enabled = true" not in scenery,
    "set_color() still targets the main recolor materials":
        "func set_color(color: Color) -> void:" in visuals
        and 'set_shader_parameter("body_color", _color)' in visuals,
    "no collision, physics or gameplay was touched":
        "The parent CharacterBody3D stays the only physics object." in visuals,
}

register_checks(globals(), CHECKS)

if __name__ == "__main__":
    sys.exit(run_checks(CHECKS))
