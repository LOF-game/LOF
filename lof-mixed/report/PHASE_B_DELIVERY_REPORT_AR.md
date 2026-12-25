# تقرير تسليم Phase B — تحسين مظهر الساحات

**التاريخ:** 22 ديسمبر 2026  
**المشروع:** LAST ONE FALLS! — Godot 4.7 stable، GL Compatibility  
**المرحلة:** Phase B فقط؛ لم أبدأ Phase C.

## IMPLEMENTED

- أُنجز تدقيق ما قبل التعديل ونسخة احتياطية كاملة. جرد الخرائط وأبعادها في [ARENA_SURFACE_AUDIT_AR.md](ARENA_SURFACE_AUDIT_AR.md)، وخطة الحماية والملفات المسموح بلمسها في [PHASE_B_AUDIT_AR.md](PHASE_B_AUDIT_AR.md).
- أُعيد استخدام لوحة الألوان المركزية الموجودة `scripts/ui_tokens.gd` بدل إنشاء مورد مكرر. أُضيفت أدوار Purple وYellow وCyan وMetal وDanger وSuccess والإضاءة. القائمة وواجهات التحكم تستخدم هذا المصدر مسبقًا؛ رُبط لون الخطر الأحمر وحالتي البقاء والإقصاء بالأدوار الدلالية. تغييرات HUD ألوان فقط.
- عُدّلت معالجة مواد العالم في `scripts/scenery.gd`: الفولاذ صار رماديًا داكنًا بلمسة بنفسجية خفيفة، والأسطح الطبيعية احتفظت بلون بيئتها، والدهان التحذيري صار منخفض الاستجابة المعدنية. بقيت خامات Albedo/Normal الحالية وUV وNormal scale وRoughness التي يمررها كل سطح كما هي. خامات PBR المستخدمة بقياس 512×512، وخامات الماء 512×512.
- وُحّدت ألوان الحواف والدعامات الموجودة في `scripts/map_builder.gd`: دعم بنفسجي Graphite وحافة Cyan معدنية، وتحذير أصفر ومناطق الخطر بالأحمر. احتفظت خرائط الألوان الوظيفية بألوانها وقواعدها. لم أضف عوائق أو مجسمات أو خامات صور جديدة.
- استُخدمت ألوان Theme في إضاءة النهار والليل في `scripts/time_of_day_controller.gd`، وفي إشارات تشقق البلاطة ومثبتاتها في `scripts/obstacles/falling_tile.gd` و`assets/shaders/falling_tile_surface.gdshader`. لم تتغير مدة الانتقال، قوة الضوء، قواعد سقوط البلاطة أو Collider.
- أُضيف `tests/visual_theme_test.gd` مع مشهده ليتحقق من أدوار الألوان وخصائص PBR. كما ضُبط `tests/net_test.gd` ليواجه اللاعب الاختباري هدفه ويرصد أنيميشن الكتف على كامل نافذة الاختبار. هذا تعديل للـfixture فقط؛ لم تتغير آلية الشبكة أو سلطة المضيف.
- ملفات الشيفرة المعدلة: [ui_tokens.gd:14](scripts/ui_tokens.gd)، [cartoon_ui.gd:76](scripts/cartoon_ui.gd)، [gameplay_hud.gd:142](scripts/gameplay_hud.gd)، [scenery.gd:137](scripts/scenery.gd)، [map_builder.gd:86](scripts/map_builder.gd)، [time_of_day_controller.gd:81](scripts/time_of_day_controller.gd)، [falling_tile.gd:142](scripts/obstacles/falling_tile.gd)، [falling_tile_surface.gdshader:8](assets/shaders/falling_tile_surface.gdshader)، [net_test.gd:149](tests/net_test.gd)، واختبار اللوحة في `tests/visual_theme_test.gd` و`tests/visual_theme_test.tscn`.
- التقطت أربع صور من مشاهد اللعبة الفعلية داخل Godot، بدقة 1280×720: [Cloud Arena FFA](validation_evidence/phase_b/cloud_arena_ffa.png)، [Islands FFA](validation_evidence/phase_b/islands_ffa.png)، [Factory FFA](validation_evidence/phase_b/factory_ffa.png)، و[Villa / Hide & Seek](validation_evidence/phase_b/villa_hide_seek.png). استخدم الالتقاط GL Compatibility على Mesa llvmpipe؛ هذه لقطات توثيقية وليست قياس أداء هاتف.
- راجعت بصمات 12 ملفًا محميًا قبل/بعد: `project.godot`، إعداد التصدير، Player Controller، Round Manager، Network Manager، Voice Chat، Save System، ثوابت الفيزياء، ملفات الأنيميشن والـRig، ومشهد Collision للبلاطة. كلها بقيت مطابقة للنسخة الاحتياطية.

## TESTED

- فحوص Python المصدرية: **295 ناجحة، 0 متخطاة، 0 فاشلة**.
- `tools/static_check.py`: **0 أخطاء**؛ تحذير واحد لخلفية قائمة اختيارية مفقودة `assets/ui/menu/menu_bg.ogv`.
- Godot headless: `visual_theme_test`، `shader_compile_test`، `arena_night_lift_test`، `map_coverage_test`، `arena_tile_mechanics_test`، `performance_quality_test`، `potato_quality_test`، `arabic_ui_test`، `modes_test`، `smoke_test`، و`animation_visual_test` — كلها أنهت فحوصها بصفر إخفاقات.
- `map_coverage_test` أنشأ الخرائط النشطة الـ26. `smoke_test` أكمل مباراة FFA حتى النهاية وشاشة النتائج. `modes_test` بدأ FFA وTeam Battle وHide & Seek وحقق حالة اللعب وظهور اللاعبين؛ لم يختبر نهاية مباراة Team Battle كاملة.
- اختبار ENet بمضيف وعميل على Red Tile Rumble: **0 إخفاقات للطرفين**، مع تزامن البلاطات واللكمة والإقصاء والعودة إلى اللوبي. اختبار Cloud Arena بعد إصلاح تهيئة واتّباع لاعب الاختبار: **0 إخفاقات للطرفين**، بما يشمل رد فعل الكتف واللكمة.
- تصدير Android Release اكتمل. فحص `zipalign` نجح، توقيعا APK v2 وv3 صالحان، و`unzip -t` لم يجد تلفًا. بيانات الحزمة: `com.lastonefalls.game`، الإصدار 9.8.0/17، min SDK 24، target SDK 36، وARM64 + ARMv7.
- اختبار `adb devices -l` لم يجد جهازًا متصلًا.

## NOT TESTED

- لم أُثبّت APK أو ألعبه على هاتف Android. لم تُقَس FPS أو الذاكرة أو الحرارة على جهاز ضعيف؛ لا أورد أرقامًا تقديرية.
- اختبار Team Battle تحقق من بدء الجولة واللاعبين، لا من اكتمال مباراة كاملة. اختبار ENet محلي عبر loopback وليس عبر هاتفين على شبكة Wi-Fi فعلية.
- لم تُلتقط مقارنة قبل/بعد لكل خريطة؛ اللقطات الأربع توثق خرائط ممثلة فقط. بقية الخرائط بُنيت headless وفُحصت تغطيتها.
- لم يُختبر Voice Chat أو AdMob أو Save System على جهاز في هذه المرحلة؛ لم تُعدّل شيفراتها.
- أرشيف Drive `LAST_ONE_FALLS_ESSENTIAL_IMAGES.zip` لم يُنزّل بسبب `file_transfer_failed` في المحاولة السابقة؛ لم أعاين محتواه ولم أدمج أي صورة منه.

## PROBLEMS

- `modes_test` أنهى فحوصه دون إخفاق، لكنه طبع خطأ ربط `size_changed` مكررًا في `scripts/ui_kit.gd:372`. لم ألمس هذا المسار خارج Phase B.
- بعض اختبارات Godot headless أظهرت تحذيرات تنظيف موارد عند الإغلاق. لم يصاحبها إخفاق وظيفي.
- لا يوجد جهاز Android متصل، لذلك يبقى اختبار التشغيل والأداء على الجهاز الفعلي غير ممكن في هذه البيئة.

## BACKUP

- النسخة الكاملة قبل التعديلات: `/home/user/workspace/_backups/LastOneFalls_pre_PhaseB_20261222/`.
- حزمة المصدر النهائية لا تتضمن كاش Godot القابل لإعادة التوليد؛ تتضمن التقرير وسجل الاختبار ولقطات Phase B.

## التسليم

- APK: `/home/user/workspace/build/LastOneFalls_PhaseB_Final.apk`
- حزمة المشروع: `/home/user/workspace/LastOneFalls_PhaseB_Project.zip`
- SHA-256 للـAPK: `84ff1519fb48a8e19c588b78c26428fc64e1519b2fac84b3e9ae214db60993c7`
- سجل الاختبار: [PHASE_B_TEST_LOG_AR.txt](PHASE_B_TEST_LOG_AR.txt)

توقفت عند نهاية Phase B كما طلبت؛ أنتظر مراجعتك قبل بدء Phase C.
