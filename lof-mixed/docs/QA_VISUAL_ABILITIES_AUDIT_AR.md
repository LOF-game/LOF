# تقرير QA بصري ووظيفي — Last One Falls!
## فحص شامل للواجهات مع تركيز على القدرات الخارقة (Superpowers / Abilities)

**التاريخ:** 2026-12-30
**الفرع:** `arena/e0806822-lof` — الكود المطلوب فحصه: commit `5340c78` ("Add equippable abilities system and touch-control fixes")
**المحرك:** Godot 4.7-stable

---

## 1. طريقة الاختبار (لقطات حقيقية + تفاعل فعلي، مش قراءة كود فقط)

بسبب غياب محرك Godot وشاشة عرض على بيئة العمل، تم تشغيل اللعبة فعليًا على **GitHub Actions runner** (Xvfb + Mesa software OpenGL) عبر workflow باسم **QA Capture**، وتولت سكربت اختبار (`lof-mixed/tools/qa_full_audit.gd`) ما يلي:

- فتح كل شاشة داخل viewport بمقاس ثابت والتقاط **صور PNG حقيقية مرسومة**.
- أحجام اختبار: **1280×720** (سطح مكتب)، **800×600** (تابلت/شاشة صغيرة)، **412×915** (هاتف رأسي).
- اللغتين: **English** و**العربية (RTL)**.
- التفاعل عبر المسار الحقيقي للألعاب: أزرار وتابات، ثم `TouchControls → PlayerController._try_ability → RoundManager.request_ability` للقدرات.
- فحص تخطيطي آلي لكل عنصر واجهة مرئي: إحداثيات وأحجام، أزرار خارج الشاشة، تجاوز النص، تداخل الأزرار، وازدواج النص (outline).

**النتيجة الأخيرة:**_run_ `52759081875` نجح بالكامل وبدون أي `SCRIPT ERROR`، وتم حفظ **128 صورة** + Logs + بيانات التخطيط في مجلد `qa_output/` على نفس الفرع (وكذلك كـ Artifact باسم `qa-output` في Actions).

**الأدلة الخام:**
- `qa_output/godot_log.txt` — سجل التشغيل الكامل.
- `qa_output/qa_actions.log` — كل الضغطات ونتائج القدرات و**243 ملاحظة تخطيطية**.
- `qa_output/layout_audit.jsonl` — إحداثيات كل Control تم فحصه.

---

## 2. ملخص تنفيذي

| # | نوع المشكلة | العدد (آلي) |
|---|---|---|
| 1 | نص مكرر / outline متداخل مع النسخة المرئية | **140** instance |
| 2 | أزرار خارج حدود الشاشة | **87** instance |
| 3 | نص أزرار يتجاوز حدود الزر | **12** |
| 4 | نص Label يخرج عن مستطيلـه | **4** |

 plus **4 مشاكل وظيفية حرجة** في نظام القدرات/التابات (القسم 3)، رغم أن **وظائف القدرات نفسها شغالة** داخل المباراة (القسم 4).

---

## 3. مشاكل وظيفية حرجة — نظام القدرات الخارقة والتابات

### 3.1 🔴 تب «القدرات» (Abilities) وتب «التقدم» (Progress) **مقلوبان**

- الضغط على تب **Abilities** يحددـه بصريًا لكنه يفتح صفحة **"COLOR CHALLENGES"** (محتوى التقدم).
- الضغط على تب **Progress** يفتح صفحة **"Equipped Abilities"** (كروت القدرات).
- **السبب:** ترتيب `tab_keys` في `scripts/customization_menu.gd` ≠ ترتيب الـ `pages`:
  - التابات: `profile, colors, accessories, abilities, progress`
  - الصفحات: `profile, colors, accessories, progress, abilities`
  → فجوات 3 و4 مبدلة.

**دليل بصري:**
![تب Abilities محدد لكن المحتوى challenges](../../qa_output/en_1280_03_custom_progress.png)
![تب Progress محدد لكن المحتوى قدرات](../../qa_output/en_1280_03_abilities_initial.png)

### 3.2 🔴 في الحالة الافتراضية **لا يمكن تجهيز أي قدرة خارقة من الواجهة**

- الـ Loadout الافتراضي = `jump, punch, grab, dash` وهو بالفعل **4 = `MAX_EQUIPPED`**.
- تب القدرات يعرض **5 كروت للقدرات فقط**، ولا يعرض الأزرار الأساسية، فكيف يزيل اللاعب «dash» أو «grab» ليفتح slot؟ **لا يوجد زر Unequip للأزرار الأساسية**.
- النتيجة: كل أزرار **Equip معطلة (disabled)** بدون أي شرح للمستخدم.

**سجل الاختبار:**
```
ABILITIES_INIT owned=[] equipped=["jump","punch","grab","dash"]
ABILITY_NO_UNEQUIP_BUTTON equipped=["jump","punch","grab","dash"]
ABILITY_CLICK equip step=0 disabled=true
ABILITY_EQUIP_BLOCKED_FULL equipped=["jump","punch","grab","dash"]
```

![كل أزرار Equip معطلة بعد Unlock](../../qa_output/en_1280_03_abilities_unlocked.png)

> للاختبار فقط (Workaround)، حرّرنا slotين عبر `SaveManager.unequip_action` ثم نجح **Equip** لـ `ground_hit` و`fly` من الواجهة، وتم ربطهما باللمس (`ground_hit → grab`، `fly → dash`)، ومنع التجهيز الخامس عند امتلاء الـ4 slots يعمل صحيحًا ("full").

### 3.3 🟠 إزالة التجهيز (Unequip) **لا تُحدّث الواجهة** — حالة قديمة (stale UI)

- `SaveManager.unequip_action()` يرجّع `"removed"`، لكن شرط إعادة بناء الكروت في `_refresh_abilities_tab()` لا يتضمن هذه القيمة (يتضمن `equipped / unequipped / owned / full` فقط).
- بعد Unequip تظل الكروت تعرض **"Unequip" والـ badge والـ slot القديمة**، وأزرار Equip الأخرى تظل معطلة رغم وجود slot فاضي.

**دليل من نفس التشغيل:**
```
ABILITIES_EQUIPPED equipped=["jump","punch","ground_hit","fly"] slots={ground_hit:"grab", fly:"dash"}
ABILITY_CLICK unequip_final
ABILITIES_AFTER_ONE_UNEQUIP equipped=["jump","punch","fly"]     # النموذج تغيّر
```
لكن الصورة التالية (بعد التمرير) ما زالت تعرض **Ground Hit = "Unequip [grab]"** و**Fly = "[dash]"** رغم أن الـ slot الفعلية أصبحت `fly → grab`، وزر **Barrier معطل رغم وجود slot فاضي**.

![حالة واجهة قديمة بعد Unequip](../../qa_output/en_1280_03_abilities_scrolled.png)

**الأثر:** المستخدم مضطر يقفل التاب ويفتحه من جديد ليشاهد الحالة الحقيقية، ولا يستطيع تجهيز بديل بدون ذلك.

### 3.4 🟢 ما تم التحقق من نجاحه (وظائف القدرات الأساسية)

- **Unlock** لكل القدرات الخمس عبر أزرار الكروت ✅ (`owned=[ground_hit, fly, barrier, vortex, surge]`).
- **Equip / Unequip** عبر الواجهة ✅ (عند وجود slot).
- **ربط الـ slot باللمس** ✅: `TOUCH_TRIGGER slot=grab action=fly` — أي أن الضغط على زر اللمس فعّل القدرة `fly` فعلًا.
- **داخل مباراة حقيقية (3 bots):** تم تنفيذ `ground_hit, fly, barrier, vortex, surge` عبر دالة اللاعب، وكل واحدة دخلت في ضغط (cooldown) ورُصدت قيم متبقية: `ground_hit ≈1.8s`, `fly ≈1.1s`, `barrier =8s`, `vortex =6.5s`, `surge =9s`، وظهرت الآثار البصرية (حلقة الدرع حول اللاعب للـ **Barrier**، هالة **Surge**، وغيرها).

| القدرة | صورة الأثر داخل اللعب |
|---|---|
| Ground Hit | `qa_output/en_1280_05_ability_ground_hit.png` |
| Fly | `qa_output/en_1280_05_ability_fly.png` |
| Barrier | `qa_output/en_1280_05_ability_barrier.png` |
| Vortex | `qa_output/en_1280_05_ability_vortex.png` |
| Surge | `qa_output/en_1280_05_ability_surge.png` |
| تفعيل Fly عبر زر اللمس | `qa_output/en_1280_05_touch_fly.png` |

---

## 4. 🟠 النص المكرر / الـ outline المتداخل (العرض المشوّه الذي وصفته)

المشكلة **مؤكدة بصريًا وآليًا** (140instance)، وليست في تب الإعدادات فقط:

- تبـات الإعدادات غير النشطة: `AUDIO, VOICE, CONTROLS, GAMEPLAY, ACCESSIBILITY` (وفي العربية كل التابات).
- تبـات التخصيص: `Profile, Colors, Accessories, Abilities, Progress`.
- أزرار الرئيسية `CUSTOMIZE` و`SETTINGS`، وأزرار الجودة `Medium / POTATO`.
- **name tags** اللاعبين فوق الشخصيات داخل اللعب، وتاب `VICTORY` في شاشة النتائج.

**الميكانيزم المحتمل (من الكود):** الرسم الأصلي للـ `Button` ما زال يطبع **font outline** (`outline_size` 2–4) حتى مع شفافية نصه، وفوقه child label (`CenteredLabel`) يطبع النسخة المرئية في مكان مختلف بسبب الأيقونة → **نسختان متداخلتان: نسخة outline + نسخة مملوءة**، بالضبط كما وصفت.
الكود Relevant: `scripts/cartoon_ui.gd` — `_style_button`, `_install_centered_content`, `_sync_centered_content`, `apply_tab_style`.

![ازدواج نصوص تبـات الإعدادات](../../qa_output/en_1280_02_settings_graphics.png)
![الازدواج في العربية على الهاتف](../../qa_output/ar_412_02_settings_graphics.png)
![ازدواج أزرار القائمة الرئيسية](../../qa_output/en_1280_01_main_menu.png)

---

## 5. 🟠 أزرار ومحتوى **خارج الشاشة**

### 5.1 🔴 العربية على هاتف 412×915 (الأخطر)

- صفوف تبـات الإعدادات بعرض **614px** على شاشة عرضها **412px** → تخرج عن الحافة اليمنى.
- **زر الرجوع (Back) خارج الشاشة بالكامل** في كل صفحات الإعدادات (`x=448` أو `x=585` على شاشة 412) → **لا يمكن الرجوع من الإعدادات**.
- في تب **الألوان**: أزرار **حفظ / استعادة الافتراضي** عند `x=-137` → خارج الشاشة جهة **اليسار**.
- يظهر **شريط تمرير أفقي** في صفحة البروفايل العربية = دليل إضافي على أن المحتوى أوسع من الشاشة.

![الإعدادات العربية وأزرار خارج الشاشة](../../qa_output/ar_412_02_settings_graphics.png)
![التخصيص العربي على الهاتف](../../qa_output/ar_412_03_custom_profile.png)

### 5.2 إنجليزي 1280×720

- صفحات **الصوت / الدردشة الصوتية / التحكم**: اللوحة أوسع من الشاشة (`SettingsPage` بعرض 1228 عند `x=70`) → **زر Back** وتابا **VOICE / ACCESSIBILITY** يخرجون ≈18px عن الحافة اليمنى.
- تب **الألوان**: زر **RESET DEFAULT** يتجاوز الحافة ≈20px وزر Back ينقص ≈16px.

![صفحة الدردشة الصوتية — Back والتابات مقطوعة](../../qa_output/en_1280_02_settings_voice.png)
![تب الألوان](../../qa_output/en_1280_03_custom_colors.png)

### 5.3 إنجليزي 800×600

- من تب **القدرات**: **زر Back خارج الشاشة بالكامل** (`x=846` على شاشة 800) و**RESET DEFAULT** يتجاوز الحافة (`902 > 800`) — **حتى بعد التمرير**، يعني غير قابلين للوصول بالتمرير.

![تب القدرات على 800×600](../../qa_output/en_800_03_abilities_initial.png)

---

## 6. 🟡 تجاوز النص وتداخل الأزرار

1. **شاشة النتائج (Victory + Leaderboard):** أزرار **Achievements / PLAY AGAIN / MAIN MENU** متداخلة مع بعض، ونصوصها أطول من الأزرار فتتعدّى الحدود وتتداخل (`PLAY AGAIN` تتعدى يمينًا ويسارًا، `MAIN MENU` يفقد آخر حرف خارج الزر). وصفوف قائمة الليدر بورد تظهر **نصف مخفية وراء صف الأزرار**.
   ![شاشة النتائج وتداخل الأزرار](../../qa_output/en_1280_04_results_leaderboard.png)
2. **RESET DEFAULT:** النص أطول من الزر وحرف **T** الأخير يتعدى الإطار (مؤكد بتقريب الصورة).
3. **نافذة تأكيد Reset:** نص الوصف أطول من الحوار (عرض النص ≈1441px داخل مستطيل 824px) ويتجاوز الحافة اليمنى للحوار.
   ![نافذة Reset ونص يتجاوز الحوار](../../qa_output/en_1280_02_settings_reset_confirm.png)
4. تب **Accessories** في العربية على الهاتف: النص أطول من زر التاب.
5. زر **"Unlock colour picker (1000 coins)"** في تب الألوان: النص + الأيقونة أطول من الزر.
6. زر **"Restart training"** في Tutorial: تجاوز نص بسيط.

---

## 7. ملاحظات إضافية

- **العربية على الشاشة الطويلة:** خلفية القائمة الرئيسية لا تغطي الشاشة كاملة (شريط cyan ظاهر على اليسار/الأسفل) — `qa_output/ar_412_01_main_menu.png`.
- **العربية:** حقل **اسم اللاعب يظهر فارغًا** رغم أن الاسم محفوظ (`Player69` ويظهر صحيحًا في الإنجليزي) — Needs تأكيد يدوي، الدليل: `qa_output/ar_412_03_custom_profile.png` مقابل `en_1280_03_custom_profile.png`.
- **كروت القدرات** داخل `ScrollContainer` → الكارت الخامس (**Surge**) ظاهر بعد التمرير، أي المحتوى **قابل للوصول** ✅ (`en_1280_03_abilities_scrolled.png`).
- أزرار اللمس وأيقونات القدرات تظهر داخل اللعب وتُفعّل فعلًا ✅.

---

## 8. قيود الاختبار (مهم للصدق)

- الصوت على الـ runner كان **dummy driver** → لا تقييم صوتي فعلي، و**الميكروفون / Voice chat غير مختبرين فعليًا**.
- اللعب **محلي بـ3 bots**؛ الـ LAN / Online / الشبكة **غير مختبرة**.
- شاشة النتائج اختُبرت ببيانات تجريبية (Leaderboard ظهر بشكل صحيح).
- اللقطات من viewport بمقاسات ثابتة؛ نتائج المقاسات الصغيرة تعكس سلوك التخطيط عند نفس عرض الـ viewport.

---

## 9. توصيات إصلاح مقترحة (بالأولوية)

1. **توحيد ترتيب `tab_keys` و`pages`** في `customization_menu.gd` أو ربط كل تب بصفه مباشرة (إصلاح 3.1).
2. **إتاحة إزالة/استبدال الأزرار الأساسية** من تب القدرات، وإظهار سبب تعطيل Equip ("Loadout full") (إصلاح 3.2).
3. **إعادة بناء كروت القدرات بعد كل Unequip** (إضافة `removed` لشرط التحديث أو تحديث دائم) (إصلاح 3.3).
4. **رسم نص واحد فقط على الأزرار:** إلغاء outline الرسم الأصلي بعد تركيب `CenteredLabel`، أو استخدام الرسم الأصلي دون child label (إصلاح القسم 4).
5. **ضبط الحد الأدنى لعرض اللوحات والصفوف** على الشاشات الصغيرة (columns=1، تصغير الخط، منع التمرير الأفقي) والتأكد أن **زر Back داخل الشاشة دائمًا** (إصلاح القسم 5).
6. **تقصير عناوين أزرار النتائج أو توسيعها** ومنع تداخل صف الأزرار مع قائمة النتائج (القسم 6.1).
7. تفعيل **autowrap داخل حدود الحوار** في نافذة تأكيد Reset (القسم 6.3).

---

## 10. كيف تعيد توليد الأدلة

1. افتح Actions → **QA Capture** على الفرع `arena/e0806822-lof` (يتشغّل تلقائيًا عند تعديل `lof-mixed/tools/qa_full_audit.gd`).
2. حمّل Artifact **`qa-output`** أو افتح `qa_output/` على الفرع: الصور، `godot_log.txt`، `qa_actions.log`، `layout_audit.jsonl`.
