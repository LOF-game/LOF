# تقرير متابعة LAST ONE FALLS!

**التاريخ:** 21 ديسمبر 2026  
**المشروع:** Godot 4.7، GL Compatibility  
**النسخة المبنية:** 9.8.0، رقم الإصدار 17

## IMPLEMENTED

- حُذف مؤشر التصويب الأرضي الطويل من `player_controller.gd` ومن إعداداته وترجماته؛ لم يعد يُنشأ `AimLine`.
- أصبح مدى القتال قريبًا ويُتحقق منه على المضيف أيضًا. أقصى مدى تقريبي بين جذري اللاعبين هو **2.12م للكمة** و**2.20م للإمساك** بعد احتساب نصف قطر اللاعب وسماحية تأخر الشبكة. زاوية التفاعل الأمامية نحو 70 درجة إجمالًا. لم تتغير قوة اللكمة أو الرمية أو أزمنتهما أو نظام سلطة المضيف.
- سُوّي اختلاف الإضاءة المخبوزة في لون جسم الشخصية، وخُفّض اللمعان المعدني. بقيت ألوان اللاعبين والتفاصيل كي يظل تمييز الخصوم واضحًا.
- أُزيل من مشهد الجولة رفع الحلبة ونفاث العادم وإعلان «الحلبة ترتفع». بقي ملف مؤثر الرفع في مصدر المشروع احتياطًا، لكنه لم يعد مستخدمًا أو مضمّنًا في APK.
- أُضيفت صورتا سماء بانوراميتان أصليتان بصيغة PNG، نهار وليل، بقياس 1456×720:
  - `assets/sky/generated_day_panorama.png`
  - `assets/sky/generated_night_panorama.png`
- يدمج شيدر السماء الصورتين تدريجيًا من 50% إلى 84% من زمن الجولة. خُفّض ضوء النهار، ورُفع ملء الإضاءة الليلية. أُضيف لمعان قمري متحرك للماء عبر الشيدر بما يلائم GL Compatibility.
- حافظت الخرائط النشطة الـ26 على أرضياتها ومياهها وتصادماتها. الخريطة ذات المعرّف 24 بقيت معطلة كما كانت سابقًا، ولا تزال خانتها محفوظة للتوافق.
- لم أغيّر أحجام أزرار الهاتف؛ اختبر فحص اللمس إعدادها الافتراضي وتوزيعها الحالي.

### استكمال تكامل الخامات والبلاطات

- أُضيف جرد خريطة بخريطة في [ARENA_SURFACE_AUDIT_AR.md](ARENA_SURFACE_AUDIT_AR.md)، مع أبعاد الساحات والبلاطات المذكورة في مولّد الخرائط.
- صارت أرضيات Islands وIce Rink وConveyor Mill وWind Tunnel تستخدم خامات PBR مناسبة لبيئتها. أرضيات المدارس والبيوت والمخازن والمتاحف تميّز الآن الخشب والسيراميك والحجر والخرسانة والمعدن حسب نوع المكان.
- منصات السباق والأرصفة وقاع البحيرات تستخدم خامات PBR منفصلة. أُضيفت طبقة ماء متحركة مرئية لحوض Race Rush وبحيرة Swim Run، وربطت بإضاءة الليل؛ بقيت مناطق الماء والتصادمات كما هي.
- شقوق البلاطات الساقطة ونقاط التثبيت المغناطيسية Cyan تظهر تدريجيًا خلال التحذير على الجودة المتوسطة والعالية؛ إعداد POTATO يستخدم وميض المادة القياسي لتقليل كلفة الشيدر.
- بقيت صور البلاطات الست الشفافة القديمة في مشروع المصدر، لكنها غير مربوطة بأي مشهد أو سكريبت تشغيل. استُبعدت هي وأطلس Cloud Arena غير المستخدم من APK؛ بقيت خامات PBR المربوطة بالخرائط داخله.
- لم تُحذف أصول أو خرائط من مصدر Godot؛ أُخرجت الأصول غير المستخدمة من حزمة Android فقط.

**ملفات هذه المرحلة:** `scripts/scenery.gd`, `scripts/map_builder.gd`,
`scripts/obstacles/falling_tile.gd`, `assets/shaders/falling_tile_surface.gdshader`,
`export_presets.cfg`, `assets/maps/cloud_arena/README.md`,
`tests/map_coverage_test.gd`, `tests/arena_tile_mechanics_test.gd`,
`tests/performance_quality_test.gd`, `tests/test_new_maps.py`,
`ARENA_SURFACE_AUDIT_AR.md`.

**ملفات المراحل السابقة ضمن هذه النسخة:** `scripts/game_constants.gd`,
`scripts/player_controller.gd`, `scripts/round_manager.gd`, `scripts/arena.gd`,
`scripts/time_of_day_controller.gd`, `scripts/character/contender_visuals.gd`,
`scripts/settings_manager.gd`, `scripts/settings_menu.gd`, `scripts/locale.gd`,
`assets/shaders/sky_dual.gdshader`, `assets/shaders/hazard_surface.gdshader`,
`assets/sky/generated_day_panorama.png`, `assets/sky/generated_night_panorama.png`,
`tests/animation_visual_test.gd`, `tests/arena_night_lift_test.gd`,
`tests/command_rules_test.gd`, `tests/test_toon_look_invariants.py`,
`tests/test_v7_photorealistic_maps.py`, `tests/test_world_water_only_invariants.py`.

## TESTED

- Godot 4.7 headless: فحص المشروع واستيراد صور السماء اكتمل؛ اختبار الشيدرات قال إن جميع الشيدرات جُمّعت بنجاح.
- `tools/static_check.py`: **0 أخطاء** وتحذير واحد لخلفية قائمة اختيارية مفقودة: `assets/ui/menu/menu_bg.ogv`.
- فحوص Python المباشرة: **29/29 وحدة و291 مجموعة فحص ناجحة**. `pytest` غير مثبت، لذلك شُغّلت دوال الفحص مباشرة.
- `arena_night_lift_test`: انتقال النهار/الليل، البانورامتان، لمعان الماء، وعدم رفع الحلبة: **0 فشل**.
- `command_rules_test`: رفض الإمساك واللكم من 3 أمتار وقبول الإمساك القريب: **0 فشل**.
- `grab_carry_test` و`animation_visual_test` مع تعطيل التقاط PNG: الإمساك القريب، خطوات دون انزلاق مرصود، القفز والهبوط، قبضة الرسغ، تناوب اللكمة، السباحة، الحمل والرمي: **0 فشل**.
- `smoke_test`: حركة اللاعب، القفزتين، منع الثالثة، الهبوط، التصادم، البلاطة، القائمة والاتصال المحلي: **0 فشل**.
- `map_coverage_test`: إنشاء الخرائط النشطة الـ26 وفحص الماء وخامات الجزر والجليد والمعدن والبيوت والسطوح المائية الجديدة: **0 فشل**.
- `touch_controls_compact_test`: توزيع عصا الحركة والأزرار ومناطق اللمس الافتراضية: **0 فشل**.
- `arabic_ui_test`: العربية RTL، الإنجليزية LTR، الخط، القوائم وخريطة الاختيار: **0 فشل**.
- `settings_quality_test`: مستويات الجودة والسماء والإضاءة: **0 فشل**.
- `performance_quality_test` و`potato_quality_test`: إعدادات Low/POTATO/High وبناء الجولة على الجودة الأضعف: **0 فشل**؛ عُدّل فحص القائمة ليقارن وجود الأزرار دون افتراض ترتيب تخزينها.
- `arena_tile_mechanics_test`: اللون الآمن، تسلسل سقوط البلاطات، والتشققات ونقاط التثبيت الظاهرة قبل السقوط مع بقاء المصادم الحالي: **0 فشل**.
- اختبار ENet بمضيف وعميل على **Red Tile Rumble** بعد تحديث الخامات: مزامنة اللاعب والبلاطات، الضربة، الإقصاء والعودة إلى اللوبي: **0 فشل لدى الطرفين**.
- `shader_compile_test`: جميع الشيدرات جُمّعت، ومنها شيدر تشقق البلاطة والماء.
- APK المحدث: `../build/LastOneFalls_Arena_Tile_Integration.apk`؛ الحجم **81,627,485 بايت**، ومحاذاة `zipalign -c 4` صحيحة، وتوقيعا v2 وv3 صالحان. الحزمة `com.lastonefalls.game` وتدعم `arm64-v8a` و`armeabi-v7a`.
- SHA-256 للـAPK: `58c3c83542c1ad845a8d51651e7faf957ec63a21fb4151cc2c5e7ea6aff26cd3`.

## NOT TESTED

- لم يُثبّت APK على هاتف أو محاكي. فحص `adb devices` لم يجد جهازًا.
- لم ألتقط صورًا داخل اللعبة قبل/بعد؛ التشغيل كان headless بلا شاشة رسومية. صور السماء الأصلية متاحة، لكن شكلها بعد العرض على جهاز Android لم يُراجع بصريًا.
- لم يُقَس معدل الإطارات أو الحرارة أو الذاكرة على هاتف منخفض المواصفات.
- لم تُراجع صورة كل خريطة على شاشة فعلية أو تُقَس الفواصل وUV بصريًا؛ تغطية الخرائط والخامات كانت headless.
- مؤثر الماء يعطي لمعانًا قمريًا عبر الشيدر؛ لم أستخدم SSR أو انعكاس شاشة فعليًا في مسار GL Compatibility.

## PROBLEMS

- عثرت على `LAST_ONE_FALLS_ESSENTIAL_IMAGES.zip` في Drive بحجم 19,114,100 بايت، لكن أداة Drive أعادت `file_transfer_failed` ولم تحفظه في مساحة العمل. لذلك لم أستطع تحليل بلاطاته أو دمجها أو حذف أصول اعتمادًا عليه.
- رفض موصل Drive رفع APK وحزمة المصدر بسبب حد حجم النقل؛ الملفات النهائية متاحة محليًا.
- اختبار ENet الافتراضي على Cloud Arena لم ينجح في فحصي اصطدام/لكمة لدى العميل في تشغيل واحد، بينما اجتاز الاختبار نفسه على Red Tile Rumble كاملًا لدى المضيف والعميل. لم أغيّر شبكة اللعبة لمعالجة هذا الاختلاف؛ يلزم فحص Cloud Arena على جهازين إذا كانت تلك الخريطة هي المقصودة تحديدًا.
- بعض اختبارات headless أظهرت تحذيرات تنظيف موارد عند الإغلاق، رغم إنهائها بصفر فشل وظيفي.
- تعليمات الطلب تمنع تغيير الفيزياء والتصادمات، وفي الوقت نفسه تطلب أن تنفصل البلاطات كـ`RigidBody3D`. أبقيت نظام السقوط الحالي كما هو: `StaticBody3D` مع تحذير، تعطيل المصادم، وتحريك بصري لأسفل. لم أحوّله إلى جسم فيزيائي حر.
- لم تُحذف خرائط أو أصول مصدر. ملف `arena_launch_vfx.gd` محفوظ في المشروع لكنه مستبعد من APK وغير مستخدم.

## BACKUP

- نسخة المشروع قبل تعديلات الشيفرة: `../_backups/LastOneFalls_pre_visual_followup_20261220/`
- نسخة ما قبل استكمال خامات الخرائط والبلاطات: `../_backups/LastOneFalls_Mobile_pre_remaining_tile_pass_20261221/`
- نسخة إعدادات محرر Godot قبل تصحيح مسار SDK: `../_backups/editor_settings-4.7.tres.pre_android_export_20261220`

## ملفات التسليم

- APK: `../build/LastOneFalls_Arena_Tile_Integration.apk`
- حزمة المشروع بدون كاش Godot القابل لإعادة التوليد: `../LastOneFalls_Mobile_Arena_Integration_Project.zip`
- سجل الاختبارات: `VISUAL_FOLLOWUP_TEST_LOG_AR.txt`
- جرد الخرائط والخامات: `ARENA_SURFACE_AUDIT_AR.md`
- بصمات SHA-256: `../LastOneFalls_Arena_Integration_SHA256SUMS.txt`
- البانوراما النهارية: `assets/sky/generated_day_panorama.png`
- البانوراما الليلية: `assets/sky/generated_night_panorama.png`
