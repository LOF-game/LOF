# تدقيق المرحلة A — قبل تحديث المظهر

**التاريخ:** 22 ديسمبر 2026  
**المشروع:** `LastOneFalls_Mobile`  
**المحرك:** Godot 4.7 stable  
**المصيّر:** GL Compatibility، مع ETC2/ASTC لاستيراد خامات Android  
**حالة المصدر:** مشروع قائم؛ لا إعادة بناء من الصفر.

## نتائج الفحص

- أُنشئت نسخة كاملة مطابقة للمشروع قبل أي تعديل في:
  `/home/user/workspace/_backups/LastOneFalls_pre_PhaseB_20261222/`
- تحتوي اللعبة على 26 خريطة نشطة: المعرّفات 0–23 و25–26. المعرّف 24 متقاعد ومحجوز للتوافق.
- مولّد الخرائط `scripts/map_builder.gd` يحدد الهندسة والمواد لكل خريطة. أبعاد الأرضيات والبلاطات المعروفة، وموادها، موجودة في `ARENA_SURFACE_AUDIT_AR.md`.
- مخزون خامات `assets/textures/realistic/`: أزواج Albedo/Normal للأسطح بقياس 512×512؛ خرائط الماء 512×512؛ صور الفقاعات والرش 64×64. تستخدم `scripts/scenery.gd` أسماء الأسطح وUV وRoughness وNormal scale وMetallic.
- الخامات مستعملة عبر `Scenery.surface_mat()` و`Scenery.floor_mat()` ثم يربطها مولّد الخرائط والبلاطات. لا تُستبدل خامة قبل التحقق من ملفها واستخدامها.
- `scripts/ui_tokens.gd` هو مصدر ألوان مركزي مستخدم عبر `cartoon_ui.gd` وشاشات القائمة والإعدادات وبعض عناصر HUD. سيُوسّع كمرجع موحد لأدوار الألوان بدل إنشاء لوحة مكررة.
- إعداد Android الحالي في `export_presets.cfg` هو Release موقّع، ويدعم ARM64 وARMv7. سيبقى كما هو.
- حزمة صور Drive `LAST_ONE_FALLS_ESSENTIAL_IMAGES.zip` لم تُنزّل في المحاولة السابقة؛ محتواها غير مفحوص، ولن تُستخدم أو تُنسب إليها تغييرات.

## الملفات التي ستُلمس

- `scripts/ui_tokens.gd`: إضافة أسماء أدوار موحدة للوحة الحالية.
- `scripts/cartoon_ui.gd` و`gameplay_hud.gd`: ربط حالة الخطر/الإقصاء باللون الأحمر الدلالي وحالة البقاء بلون النجاح؛ ألوان فقط.
- `scripts/scenery.gd`: تطبيق أدوار المعدن والإضاءة على مواد العالم، مع إبقاء خرائط Albedo/Normal وUV.
- `scripts/map_builder.gd`: توحيد لون الحواف والدعامات المرئية الموجودة فقط.
- `scripts/obstacles/falling_tile.gd` و`assets/shaders/falling_tile_surface.gdshader`: استخدام الأصفر للتحذير وCyan لنقاط التثبيت.
- `scripts/time_of_day_controller.gd`: ربط ألوان الضوء والبيئة بأدوار لوحة الألوان دون تغيير مدة الانتقال أو سلوكه.
- `tests/visual_theme_test.gd` و`tests/visual_theme_test.tscn`: اختبار قيم لوحة الألوان وخامات PBR.
- `tests/net_test.gd`: ضبط اتجاه لاعب الاختبار نحو الهدف ورصد أنيميشن الكتف عبر نافذة زمنية؛ تعديل fixture للاختبار فقط، بلا تغيير في تنفيذ الشبكة.
- تقرير المرحلة وسجلها.

## الملفات والأنظمة التي لن تُلمس

- `project.godot` وإعدادات التصدير Android.
- Network Manager وMatch Manager وGame Modes وسلطة المضيف.
- Player Controller، قيم Physics/Mass/Gravity، Collision shapes ومراكزها وأبعادها.
- Voice Chat، Save System، AdMob، Rigs، Skeletons، Animation Tree، والأنيميشن.
- تخطيط HUD والتفاعل، أزرار اللمس، الكاميرا، الشخصيات، وأنظمة القتال والإمساك والدفع.
- هندسة الخرائط، مواقع وأبعاد البلاطات، عدد الخرائط، وظائف العناصر، أو ملفات الصور الأصلية.

لن تُحذف خريطة أو خامة من المشروع في هذه المرحلة، ولن تُضاف إضاءة ديناميكية أو عقبة جديدة.
