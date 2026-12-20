# لافتات المحلات في الماتش

## البطحاء عند مستوى العين

| قبل | بعد |
|---|---|
| ![قبل ٥ م](riyadh_night_2/before_front_5.webp) | ![بعد ٥ م](riyadh_night_2/after_front_5.webp) |
| ![قبل ١٥ م](riyadh_night_2/before_front_15.webp) | ![بعد ١٥ م](riyadh_night_2/after_front_15.webp) |
| ![قبل ٤٠ م](riyadh_night_2/before_front_40.webp) | ![بعد ٤٠ م](riyadh_night_2/after_front_40.webp) |

من أعلى لأسفل عند ٥ و١٥ و٤٠ مترًا، البطحاء · ليلًا · العالي. الكاميرا على ارتفاع ١٫٧ م. لقطة الأربعين مترًا مائلة ٥٠ درجة حتى يظل المحل في مجال الرؤية من الطريق.

فحصنا 95 واجهة على الخريطة الكاملة. عدد اللوحات بلا رقم مبنى **0**. استخدم الشارع 34 تصميمًا، وتكرر التصميم 0 مرة بين 99 زوجًا على بُعد أقل من ١٥ م وواجهات متقاربة الاتجاه. عدد أسطح الصناديق 1، ومجموع مثلثاتها 1140.

## القياسات

تطابقت ملفات PNG الأصلية على المنخفض في كل أزواج الرياض الاثني عشر، ليلًا وظهرًا، مع ثبات الرسمات والبدائيات. على العالي أضافت الصناديق رسمة واحدة و١١٤٠ مثلثًا ظهرًا. ليلًا استبدلت سطح الكلمات البالغ ١٩٠ مثلثًا بسطح الصناديق، فكانت الزيادة ٩٥٠ مثلثًا وصفر رسمات. [بصمات ملفات PNG قبل تحويلها إلى WebP](captures.sha256).

التقطنا الإطارات في الماتش الكامل على Godot 4.7.2 بوضع Compatibility وMesa llvmpipe بدقة ١٢٨٠ × ٧٢٠. لا توجد بوتات في مقارنة الصور. في كل زاوية ثبّتنا المحاكاة والكاميرا بعد تحميل الواجهات، وبادلنا طبقة المحلات فقط داخل نفس الماتش بين كود الأساس `c838fc62` ونسخة الفرع. استخدمنا نسخة مؤقتة من `tools/spot_shots.gd` للقياس، دون تعديل اللعبة لأجل الصور. كل ملف WebP في التقرير تحويل مباشر من اللقطة، بلا تركيب أو تصحيح ألوان.

الأرقام من إجمالي محرك الرسم للإطار. تُعرض البدائيات كما أبلغ عنها `RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME`. الفرق الهندسي محسوب من عدد الصناديق ومثلثات كل صندوق. بعد أربعة إطارات استقرار لكل حالة، حُسب المعدل والزمن في زاويتين فقط من الوقت الحقيقي لـ١٦ إطار رسم متتاليًا دون حفظ لقطات أثناء التوقيت. الشرطة في الجداول تعنيان عدم قياس الزمن. سرعة الرسم البرمجي مع إيقاف المحاكاة لا تمثل سرعة اللعب أو أداء Android. [كل الأرقام ومسارات الصور](measurements.csv).

| الزاوية والإعداد | رسمات قبل | بعد | بدائيات قبل | بعد | FPS قبل | بعد | مللي ثانية قبل | بعد |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| البطحاء · ليلًا · العالي · شمال البطحاء | 292 | 292 | 750466 | 751416 | 1.09 | 1.05 | 916.91 | 950.47 |
| البطحاء · ليلًا · العالي · ١٥ م | 183 | 183 | 566810 | 567760 | 1.28 | 1.35 | 783.65 | 740.06 |
| البطحاء · ظهرًا · العالي · شمال البطحاء | 289 | 290 | 722975 | 724115 | 1.17 | 1.2 | 856.01 | 836.56 |
| البطحاء · ظهرًا · العالي · ١٥ م | 196 | 197 | 567669 | 568809 | 1.36 | 1.33 | 735.96 | 752.39 |
| البطحاء · ليلًا · المنخفض · شمال البطحاء | 194 | 194 | 357534 | 357534 | 4.0 | 3.87 | 249.74 | 258.53 |
| البطحاء · ليلًا · المنخفض · ١٥ م | 136 | 136 | 249617 | 249617 | 4.61 | 4.71 | 216.77 | 212.28 |
| البطحاء · ظهرًا · المنخفض · شمال البطحاء | 192 | 192 | 358600 | 358600 | 3.68 | 3.82 | 271.78 | 262.03 |
| البطحاء · ظهرًا · المنخفض · ١٥ م | 138 | 138 | 259289 | 259289 | 4.44 | 4.32 | 225.11 | 231.31 |

## كل الزوايا بالترتيب نفسه

### البطحاء · ليلًا · العالي

| زاوية | قبل | بعد | فرق الرسمات | فرق البدائيات |
|---|---|---|---:|---:|
| ٥ م | ![قبل](riyadh_night_2/before_front_5.webp) | ![بعد](riyadh_night_2/after_front_5.webp) | +0 | +950 |
| ١٥ م | ![قبل](riyadh_night_2/before_front_15.webp) | ![بعد](riyadh_night_2/after_front_15.webp) | +0 | +950 |
| ٤٠ م | ![قبل](riyadh_night_2/before_front_40.webp) | ![بعد](riyadh_night_2/after_front_40.webp) | +0 | +950 |
| جنوب البطحاء | ![قبل](riyadh_night_2/before_batha_s.webp) | ![بعد](riyadh_night_2/after_batha_s.webp) | +0 | +950 |
| وسط البطحاء | ![قبل](riyadh_night_2/before_batha_m.webp) | ![بعد](riyadh_night_2/after_batha_m.webp) | +0 | +950 |
| شمال البطحاء | ![قبل](riyadh_night_2/before_batha_n.webp) | ![بعد](riyadh_night_2/after_batha_n.webp) | +0 | +950 |

### البطحاء · ظهرًا · العالي

| زاوية | قبل | بعد | فرق الرسمات | فرق البدائيات |
|---|---|---|---:|---:|
| ٥ م | ![قبل](riyadh_noon_2/before_front_5.webp) | ![بعد](riyadh_noon_2/after_front_5.webp) | +1 | +1140 |
| ١٥ م | ![قبل](riyadh_noon_2/before_front_15.webp) | ![بعد](riyadh_noon_2/after_front_15.webp) | +1 | +1140 |
| ٤٠ م | ![قبل](riyadh_noon_2/before_front_40.webp) | ![بعد](riyadh_noon_2/after_front_40.webp) | +1 | +1140 |
| جنوب البطحاء | ![قبل](riyadh_noon_2/before_batha_s.webp) | ![بعد](riyadh_noon_2/after_batha_s.webp) | +1 | +1140 |
| وسط البطحاء | ![قبل](riyadh_noon_2/before_batha_m.webp) | ![بعد](riyadh_noon_2/after_batha_m.webp) | +1 | +1140 |
| شمال البطحاء | ![قبل](riyadh_noon_2/before_batha_n.webp) | ![بعد](riyadh_noon_2/after_batha_n.webp) | +1 | +1140 |

### البطحاء · ليلًا · المنخفض

| زاوية | قبل | بعد | فرق الرسمات | فرق البدائيات |
|---|---|---|---:|---:|
| ٥ م | ![قبل](riyadh_night_0/before_front_5.webp) | ![بعد](riyadh_night_0/after_front_5.webp) | +0 | +0 |
| ١٥ م | ![قبل](riyadh_night_0/before_front_15.webp) | ![بعد](riyadh_night_0/after_front_15.webp) | +0 | +0 |
| ٤٠ م | ![قبل](riyadh_night_0/before_front_40.webp) | ![بعد](riyadh_night_0/after_front_40.webp) | +0 | +0 |
| جنوب البطحاء | ![قبل](riyadh_night_0/before_batha_s.webp) | ![بعد](riyadh_night_0/after_batha_s.webp) | +0 | +0 |
| وسط البطحاء | ![قبل](riyadh_night_0/before_batha_m.webp) | ![بعد](riyadh_night_0/after_batha_m.webp) | +0 | +0 |
| شمال البطحاء | ![قبل](riyadh_night_0/before_batha_n.webp) | ![بعد](riyadh_night_0/after_batha_n.webp) | +0 | +0 |

### البطحاء · ظهرًا · المنخفض

| زاوية | قبل | بعد | فرق الرسمات | فرق البدائيات |
|---|---|---|---:|---:|
| ٥ م | ![قبل](riyadh_noon_0/before_front_5.webp) | ![بعد](riyadh_noon_0/after_front_5.webp) | +0 | +0 |
| ١٥ م | ![قبل](riyadh_noon_0/before_front_15.webp) | ![بعد](riyadh_noon_0/after_front_15.webp) | +0 | +0 |
| ٤٠ م | ![قبل](riyadh_noon_0/before_front_40.webp) | ![بعد](riyadh_noon_0/after_front_40.webp) | +0 | +0 |
| جنوب البطحاء | ![قبل](riyadh_noon_0/before_batha_s.webp) | ![بعد](riyadh_noon_0/after_batha_s.webp) | +0 | +0 |
| وسط البطحاء | ![قبل](riyadh_noon_0/before_batha_m.webp) | ![بعد](riyadh_noon_0/after_batha_m.webp) | +0 | +0 |
| شمال البطحاء | ![قبل](riyadh_noon_0/before_batha_n.webp) | ![بعد](riyadh_noon_0/after_batha_n.webp) | +0 | +0 |

## اختبار سقوط مبنى على الخريطة الكاملة

شغّلنا `WOW_SPOT_FALL=1 WOW_SPOT_FALL_DEBUG=1` على `plane_drop` بالليل على العالي. اختارت الأداة المبنى ١٥١ بارتفاع ٧٫٣ م. غاب اسم `StreetLightboxes` عن قائمة المجسمات غير الموسومة فوقه، وظهرت ثلاثة مجسّمات بأسماء مولدة. هذه قراءة لنطاق المبنى الذي اختارته أداة الخريطة. يتحقق اختبار اللوحتين المنفصل من نزول لوحة بعينها دون المساس بجارتها.

| البداية | ثانيتان | سبع ثوانٍ |
|---|---|---|
| ![البداية](plane_drop.webp) | ![ثانيتان](plane_drop_fall_20.webp) | ![سبع ثوان](plane_drop_fall_70.webp) |

~~~text
SPOT plane_drop draw_calls=246 objects=246 primitives=456224 at=(-148.4871, 200.0, -61.41292)
SPOT plane_drop fall building=151 height=7.3
SPOT plane_drop fall centre=(-115.5417, -131.3833) from=(-148.4871, -61.41292)
SPOT plane_drop fall tagged meshes=1182
SPOT fall untagged over it { "@MeshInstance3D@ (MeshInstance3D)": 1, "@MultiMeshInstance3D@ (MultiMeshInstance3D)": 2 }
SPOT plane_drop fall t=0.4 draw_calls=253 primitives=459659
SPOT plane_drop fall t=1.2 draw_calls=253 primitives=459659
SPOT plane_drop fall t=2.0 draw_calls=253 primitives=459659
SPOT plane_drop fall t=2.8 draw_calls=252 primitives=459581
SPOT plane_drop fall t=3.6 draw_calls=252 primitives=459581
SPOT plane_drop fall t=4.6 draw_calls=252 primitives=459581
SPOT plane_drop fall t=7.0 draw_calls=252 primitives=459581
~~~

## تكرار التصوير

على كل نسخة من المشروع، من مجلد اللعبة بعد الاستيراد، استخدم مجلدًا مختلفًا لكل وقت وإعداد. استبدل `night` بـ `noon` للظهر و`2` بـ `0` للمنخفض. سمِّ الخريطة `cairo_downtown` واختر `merit` لشارع مريت باشا.

~~~sh
WOW_SPOT_ONLY=batha_s,batha_m,batha_n godot --path . --resolution 1280x720 --rendering-method gl_compatibility --disable-vsync -- --wow-host --wow-bots=0 --wow-seed=0 --wow-map=riyadh --wow-gfx=2 --wow-time=night --wow-spot-shots=/tmp/batha-night,after
~~~

تلتقط الأداة الأصلية مرجع الشارع في كل تشغيل. استخدمنا أيضًا زوايا عين من نوع `point` في نسخة القياس المؤقتة، والأرقام بالترتيب س، ص، ع، ثم إحداثيات الهدف.

~~~text
riyadh ["front_5", "point", "", [456.88603, 1.7, 7.6474, 461.36, 2.84, 5.415]],
riyadh ["front_15", "point", "", [447.93809, 1.7, 12.11219, 461.36, 2.84, 5.415]],
riyadh ["front_40", "point", "", [452.03442, 1.7, 44.31273, 461.36, 2.84, 5.415]],
~~~

[الأطلس والاختبارات المعزولة](README.md)
