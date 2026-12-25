# Cloud Arena Tile Art (Source Archive)

- `tiles/cloud_hex_sky.png`, `tiles/cloud_hex_mint.png`,
  `tiles/cloud_pent_lavender.png`, `tiles/cloud_pent_peach.png`,
  `tiles/cloud_quad_mint.png`, and `tiles/cloud_quad_coral.png` are six separate
  1024×1024 transparent PNG concept tiles.
- `tiles/source_ai/` contains the original generated source images.
- `cloud_floor_ai_source.png` and `cloud_floor_albedo.png` are archived
  previews/source material. The current runtime map builder does not reference
  them or the six concept tiles.
- The active Cloud Arena uses the existing 3D tiered floor and the PBR
  `arena_plate` / `falling_plate` materials. Those preserve its real geometry
  and CollisionShape3D layout.
- All archived PNGs remain in the Godot source project. Unused Cloud Arena
  concept images are excluded from the Android APK to reduce its size.
