# سماء الظهر في البطحاء والعليا

26 ديسمبر 2026 · [تعديل السماء](https://github.com/AhmedElashry20/world-of-warriors/commit/46ca4de58f376c330d4081468ce34bbeb5341acf) · المرجع [398859f8](https://github.com/AhmedElashry20/world-of-warriors/commit/398859f88ba824d3257075184df32ab57985ff83) · [القياسات الخام](metrics.csv)

كان حساب إضاءة السحب يقرأ اتجاه أول ضوء ولونه حتى عندما أضاءت الشمس المدينة وحدها. في تلك الحالة يستخدم الشيدر الآن اتجاه شمس الظهر من البانوراما ولونها من إعداد الوقت. يُبقي نفس خامة السماء وصورتي البانوراما والضوضاء. يضيء السحب من جهة الشمس، ويتدرج من الأزرق إلى لون الغبار قرب الأفق. لا أصول جديدة ولا مرحلة رسم إضافية.

يقتصر التعديل على `noon_city` في الرياض والعليا على المتوسط والعالي والفائق للهاتف. يحتفظ المنخفض، والفائق المكتبي، وباقي المدن والأوقات بمسارها الأصلي. يظلّ عيب السماء القديمة على المنخفض خارج نطاق الإصلاح. لم أغيّر ضباب المسافات أو إضاءة الطائرة.

## من الماتش على العالي

| الزاوية | قبل | بعد |
|---|---|---|
| شمال البطحاء | ![قبل، batha_n](riyadh-2-noon/before_batha_n.webp) | ![بعد، batha_n](riyadh-2-noon/after_batha_n.webp) |
| العليا | ![قبل، kingdom](riyadh_olaya-2-noon/before_kingdom.webp) | ![بعد، kingdom](riyadh_olaya-2-noon/after_kingdom.webp) |
| سطح في البطحاء | ![قبل، batha_roof](riyadh-2-noon/before_batha_roof.webp) | ![بعد، batha_roof](riyadh-2-noon/after_batha_roof.webp) |
| الهبوط فوق البطحاء | ![قبل، plane_drop](riyadh-2-noon/before_plane_drop.webp) | ![بعد، plane_drop](riyadh-2-noon/after_plane_drop.webp) |

## التحقق من اللون

في كل صورة `batha_n` أخذت 192 × 120 بكسل بدءًا من (16، 8) أعلى اليسار، على صور PNG الأصلية. أحسب البكسل داكنًا إذا كان `0.2126 R + 0.7152 G + 0.0722 B < 10.2` على مقياس 255. وأحسبه أخضر زائدًا إذا تجاوزت قناته الخضراء أكبر القناتين الباقيتين بأكثر من 8. هذه عيّنة ثابتة من السماء، ولا يدخل لون النخيل واللافتات في الحكم.

| الجودة | داكن قبل من 23,040 | داكن بعد | أخضر زائد بعد | وسيط RGB بعد | رسمات قبل وبعد | عناصر قبل وبعد |
|---|---:|---:|---:|---|---:|---:|
| منخفض | 23,040 | 23,040 | 0 | 0/0/0 | 206 | 378,925 |
| متوسط | 23,040 | 0 | 0 | 129/169/201 | 238 | 558,082 |
| عالٍ | 23,040 | 0 | 0 | 134/170/203 | 285 | 733,853 |
| فائق للهاتف | 23,040 | 0 | 0 | 134/170/203 | 290 | 739,157 |

## زمن الرسم في إعادة منفردة

ماتش جديد، `batha_n` على العالي، بعد توقف الاختبارات وباقي جلسات الرسم. ثبّتُّ الكاميرا والمحاكاة، وانتظرت 10 إطارات قبل قياس كل دفعة من 8 إطارات. عكست ترتيب النسختين في الدفعات الوسطى. حسبت المتوسط من مجموع الزمن الفعلي بين إشارات `frame_post_draw`. عدد الإطارات لكل نسخة 24.

| النسخة | رسمة | عناصر رسم | إطار/ث | متوسط مللي ثانية | وسيط مللي ثانية |
|---|---:|---:|---:|---:|---:|
| قبل | 285 | 736,251 | 1.047 | 955.13 | 945.34 |
| بعد | 285 | 736,251 | 1.022 | 978.25 | 977.32 |

| الدفعة | الحالة | زمن كل إطار بالميكروثانية | بكسلات داكنة بالعينة |
|---:|---|---|---:|
| 1 | بعد | 985232 · 911214 · 964328 · 955570 · 945271 · 991352 · 924530 · 1180567 | 0 |
| 2 | قبل | 969519 · 1025233 · 913629 · 940441 · 922540 · 1014132 · 969242 · 962259 | 23,040 |
| 3 | قبل | 904490 · 921364 · 934289 · 932068 · 926057 · 937986 · 931037 · 1064958 | 23,040 |
| 4 | بعد | 987561 · 1037807 · 988301 · 983641 · 949131 · 955982 · 906629 · 1011655 | 0 |
| 5 | بعد | 981515 · 969291 · 988957 · 973115 · 1027422 · 990841 · 938471 · 929578 | 0 |
| 6 | قبل | 961278 · 971417 · 950232 · 980073 · 972281 · 923304 · 927925 · 967294 | 23,040 |

زاد متوسط زمن الإطار في العينة بمقدار 23.12 مللي ثانية (2.42%)، رغم ثبات عدد الرسمات. النتائج تخص رسمًا برمجيًا على حاسوب Linux عبر Mesa llvmpipe. هذه عينة قصيرة من عرض ثابت. عدد أوامر الرسم ثابت، وقد تختلف كلفة التظليل. أداء أندرويد الفعلي وحركة اللاعب على جهاز حقيقي لم يُقاسا.

## كل المقارنات

في 35 مقارنة بقي عدد الرسمات وعدّاد `TOTAL_PRIMITIVES_IN_FRAME` متساويين قبل وبعد. العداد يشمل ما يرسمه المحرّك في الإطار، وقد يضم أوضاع رسم غير المثلثات. تطابقت صور المنخفض العشر في 9,216,000 بكسل، وتطابقت 14 من 14 صور ليلية.

يفتح كل رابط صورة بالحجم الكامل. أزمنة هذه الجولة لعينة واحدة من 4 إطارات لكل حالة، بعضها بالتزامن مع اختبارات المعالج. المرجع للتوقيت هو الإعادة المنفردة أعلاه. اختلف إجمالي العناصر بين تشغيلين مستقلين للشارع نفسه، لكنه ظل ثابتًا داخل كل زوج.

### الظهر

| المدينة | الجودة | الزاوية | الصورتان | رسمات الحالتين | عناصر الحالتين | إطار/ث قبل | إطار/ث بعد | بكسلات مختلفة |
|---|---|---|---|---:|---:|---:|---:|---:|
| الرياض | منخفض | `batha_m` | [قبل](riyadh-0-noon/before_batha_m.webp) · [بعد](riyadh-0-noon/after_batha_m.webp) | 207 | 360,135 | 1.452 | 3.317 | 0 |
| الرياض | منخفض | `batha_n` | [قبل](riyadh-0-noon/before_batha_n.webp) · [بعد](riyadh-0-noon/after_batha_n.webp) | 206 | 378,925 | 2.609 | 1.861 | 0 |
| الرياض | متوسط | `batha_n` | [قبل](riyadh-1-noon/before_batha_n.webp) · [بعد](riyadh-1-noon/after_batha_n.webp) | 238 | 558,082 | 2.323 | 1.302 | 808,888 |
| الرياض | متوسط | `plane_drop` | [قبل](riyadh-1-noon/before_plane_drop.webp) · [بعد](riyadh-1-noon/after_plane_drop.webp) | 167 | 289,417 | 3.108 | 2.837 | 803,060 |
| الرياض | عالٍ | `batha_n` | [قبل](riyadh-2-noon/before_batha_n.webp) · [بعد](riyadh-2-noon/after_batha_n.webp) | 285 | 733,853 | 0.547 | 0.428 | 827,439 |
| الرياض | عالٍ | `batha_roof` | [قبل](riyadh-2-noon/before_batha_roof.webp) · [بعد](riyadh-2-noon/after_batha_roof.webp) | 237 | 666,538 | 1.130 | 1.020 | 851,818 |
| الرياض | عالٍ | `plane_drop` | [قبل](riyadh-2-noon/before_plane_drop.webp) · [بعد](riyadh-2-noon/after_plane_drop.webp) | 252 | 504,249 | 0.750 | 0.546 | 845,886 |
| الرياض | فائق للهاتف | `batha_n` | [قبل](riyadh-3-noon/before_batha_n.webp) · [بعد](riyadh-3-noon/after_batha_n.webp) | 290 | 739,157 | 0.379 | 0.751 | 827,913 |
| الرياض | فائق للهاتف | `plane_drop` | [قبل](riyadh-3-noon/before_plane_drop.webp) · [بعد](riyadh-3-noon/after_plane_drop.webp) | 249 | 543,969 | 1.121 | 0.454 | 845,945 |
| العليا | متوسط | `kingdom` | [قبل](riyadh_olaya-1-noon/before_kingdom.webp) · [بعد](riyadh_olaya-1-noon/after_kingdom.webp) | 99 | 503,032 | 3.187 | 4.027 | 842,767 |
| العليا | متوسط | `kingdom_air` | [قبل](riyadh_olaya-1-noon/before_kingdom_air.webp) · [بعد](riyadh_olaya-1-noon/after_kingdom_air.webp) | 130 | 528,507 | 2.243 | 2.447 | 702,330 |
| العليا | متوسط | `plane_drop` | [قبل](riyadh_olaya-1-noon/before_plane_drop.webp) · [بعد](riyadh_olaya-1-noon/after_plane_drop.webp) | 126 | 436,969 | 1.844 | 1.628 | 844,761 |
| العليا | عالٍ | `kingdom` | [قبل](riyadh_olaya-2-noon/before_kingdom.webp) · [بعد](riyadh_olaya-2-noon/after_kingdom.webp) | 137 | 766,935 | 1.341 | 1.290 | 875,211 |
| العليا | عالٍ | `kingdom_air` | [قبل](riyadh_olaya-2-noon/before_kingdom_air.webp) · [بعد](riyadh_olaya-2-noon/after_kingdom_air.webp) | 206 | 1,335,268 | 0.936 | 0.938 | 783,886 |
| العليا | عالٍ | `plane_drop` | [قبل](riyadh_olaya-2-noon/before_plane_drop.webp) · [بعد](riyadh_olaya-2-noon/after_plane_drop.webp) | 181 | 915,592 | 0.924 | 1.029 | 887,637 |
| العليا | فائق للهاتف | `kingdom` | [قبل](riyadh_olaya-3-noon/before_kingdom.webp) · [بعد](riyadh_olaya-3-noon/after_kingdom.webp) | 143 | 895,768 | 1.303 | 0.699 | 875,046 |
| العليا | فائق للهاتف | `kingdom_air` | [قبل](riyadh_olaya-3-noon/before_kingdom_air.webp) · [بعد](riyadh_olaya-3-noon/after_kingdom_air.webp) | 210 | 1,384,518 | 0.884 | 0.849 | 784,101 |
| العليا | فائق للهاتف | `plane_drop` | [قبل](riyadh_olaya-3-noon/before_plane_drop.webp) · [بعد](riyadh_olaya-3-noon/after_plane_drop.webp) | 183 | 963,599 | 0.782 | 1.105 | 887,612 |
| القاهرة | منخفض | `tahrir` | [قبل](cairo_downtown-0-noon/before_tahrir.webp) · [بعد](cairo_downtown-0-noon/after_tahrir.webp) | 91 | 216,141 | 6.481 | 5.031 | 0 |
| القاهرة | منخفض | `tahrir_air` | [قبل](cairo_downtown-0-noon/before_tahrir_air.webp) · [بعد](cairo_downtown-0-noon/after_tahrir_air.webp) | 100 | 218,419 | 4.872 | 4.302 | 0 |
| القاهرة | منخفض | `tahrir_lawn` | [قبل](cairo_downtown-0-noon/before_tahrir_lawn.webp) · [بعد](cairo_downtown-0-noon/after_tahrir_lawn.webp) | 104 | 232,686 | 4.330 | 5.545 | 0 |

### الليل

| المدينة | الجودة | الزاوية | الصورتان | رسمات الحالتين | عناصر الحالتين | إطار/ث قبل | إطار/ث بعد | بكسلات مختلفة |
|---|---|---|---|---:|---:|---:|---:|---:|
| الرياض | منخفض | `batha_m` | [قبل](riyadh-0-night/before_batha_m.webp) · [بعد](riyadh-0-night/after_batha_m.webp) | 232 | 361,177 | 3.525 | 2.404 | 0 |
| الرياض | منخفض | `batha_n` | [قبل](riyadh-0-night/before_batha_n.webp) · [بعد](riyadh-0-night/after_batha_n.webp) | 230 | 378,849 | 2.111 | 3.304 | 0 |
| الرياض | متوسط | `batha_n` | [قبل](riyadh-1-night/before_batha_n.webp) · [بعد](riyadh-1-night/after_batha_n.webp) | 269 | 586,053 | 2.785 | 2.697 | 0 |
| الرياض | عالٍ | `batha_n` | [قبل](riyadh-2-night/before_batha_n.webp) · [بعد](riyadh-2-night/after_batha_n.webp) | 340 | 793,684 | 0.782 | 0.925 | 0 |
| الرياض | فائق للهاتف | `batha_n` | [قبل](riyadh-3-night/before_batha_n.webp) · [بعد](riyadh-3-night/after_batha_n.webp) | 343 | 796,582 | 1.018 | 0.971 | 0 |
| العليا | متوسط | `kingdom` | [قبل](riyadh_olaya-1-night/before_kingdom.webp) · [بعد](riyadh_olaya-1-night/after_kingdom.webp) | 107 | 590,152 | 4.439 | 4.487 | 0 |
| العليا | متوسط | `kingdom_air` | [قبل](riyadh_olaya-1-night/before_kingdom_air.webp) · [بعد](riyadh_olaya-1-night/after_kingdom_air.webp) | 131 | 516,637 | 3.668 | 3.703 | 0 |
| العليا | عالٍ | `kingdom` | [قبل](riyadh_olaya-2-night/before_kingdom.webp) · [بعد](riyadh_olaya-2-night/after_kingdom.webp) | 144 | 864,284 | 1.452 | 1.483 | 0 |
| العليا | عالٍ | `kingdom_air` | [قبل](riyadh_olaya-2-night/before_kingdom_air.webp) · [بعد](riyadh_olaya-2-night/after_kingdom_air.webp) | 206 | 1,325,756 | 0.952 | 0.887 | 0 |
| العليا | فائق للهاتف | `kingdom` | [قبل](riyadh_olaya-3-night/before_kingdom.webp) · [بعد](riyadh_olaya-3-night/after_kingdom.webp) | 145 | 869,722 | 1.691 | 1.733 | 0 |
| العليا | فائق للهاتف | `kingdom_air` | [قبل](riyadh_olaya-3-night/before_kingdom_air.webp) · [بعد](riyadh_olaya-3-night/after_kingdom_air.webp) | 211 | 1,433,707 | 0.964 | 0.975 | 0 |
| القاهرة | منخفض | `tahrir` | [قبل](cairo_downtown-0-night/before_tahrir.webp) · [بعد](cairo_downtown-0-night/after_tahrir.webp) | 109 | 226,135 | 6.312 | 6.934 | 0 |
| القاهرة | منخفض | `tahrir_air` | [قبل](cairo_downtown-0-night/before_tahrir_air.webp) · [بعد](cairo_downtown-0-night/after_tahrir_air.webp) | 117 | 232,741 | 3.956 | 4.055 | 0 |
| القاهرة | منخفض | `tahrir_lawn` | [قبل](cairo_downtown-0-night/before_tahrir_lawn.webp) · [بعد](cairo_downtown-0-night/after_tahrir_lawn.webp) | 123 | 242,418 | 5.601 | 5.226 | 0 |

## طريقة القياس وحدودها

- Godot 4.7.2، OpenGL Compatibility، Mesa llvmpipe، بدقة 1280×720. شغّلت 16 مباراة محلية منفصلة بحسب المدينة والوقت والجودة، بلا بوتات. `--wow-phone-look` يختار مسار الهاتف. ضبطت خطوة المحاكاة بـ `--fixed-fps 4` وقست الزمن الفعلي بساعة المحرّك، ولم أستخدم قيمة خطوة المحاكاة في حساب FPS.
- كل زوج مأخوذ داخل الماتش نفسه من `--wow-spot-shots`. في أداة قياس محلية خارج الفرع حفظت لقطة الفرع، أعدت شيدر `hazy_sky` الأصلي دون تغيير بقية البيئة، ثم أعدت شيدر الفرع للتأكد من الرجوع. على المنخفض أعدت استدعاء دالة التدرج الأصلية ثم المعدلة. يظل شيدر الليل نفسه في الحالتين. هذه مقارنة للمتغير المعني داخل اللعبة. لا تمثل تشغيلين مستقلين لبنائين مختلفين.
- ظهر الرياض على العالي استخدم التحميل المعتاد. في باقي جلسات المقارنة والإعادة المنفردة علقت أداة القياس رسم العالم ثلاثي الأبعاد خلف شاشة التحميل فقط. استؤنف قبل التصوير، بعد اكتمال إنشاء الخريطة والواجهات. لم تُعدّل أداة اللقطات أو التحميل في الفرع.
- انتظرت 3 إطارات بعد تثبيت المشهد، ثم سجلت 4 إطارات قبل حفظ كل صورة. بعد إعادة شيدر الفرع قارنت إطارًا إضافيًا بعد 3 إطارات، أو 9 عند تغيير الشيدر في الجلسات اللاحقة. تغيّر بعض بكسلات الصورة الكاملة في 10 من 35 إعادة. مثلًا، بلغ متوسط الفرق المطلق في قنوات اللون عند إعادة لقطة الطائرة فوق البطحاء على العالي 1.219 من 255. رجعت عينة السماء في شارع البطحاء مطابقة على الدرجات الثلاث. لا أعتبر كل فرق في إضاءة المباني أثرًا ثابتًا للشيدر.
- قارنت RGB قبل ضغط صور العرض إلى WebP بجودة 90. يتضمن [ملف القياسات](metrics.csv) الإحداثيات، وSHA-256 لبكسلات RGB بترتيب الصفوف، وعدادات الإطار الحي الأول، وأرقام الزوج المثبت بالميكروثانية، وفرق الاسترجاع. راجع `before_` و`after_` للمقارنة المثبتة. قد يتحرك شيء بين الإطار الحي وإيقاف المحاكاة.
- 1085 اختبارًا بلا فشل و72 فحص تشغيل بلا فشل. في المحاولة الأولى غاب ملف `unreal/RulesTests/data/voice_fixture.wva` عن نسخة الاختبار المحلية، ففشل تحققان في اختبار واحد. نسخته كما هو من المرجع وأعدت المجموعة كاملة. بقيت رسائل تشخيص المحرّك في الاختبارات، منها 5,618 رسالة `!is_inside_tree()` ورسائل الصوت وتحليل JSON و10 موارد مستخدمة عند الإغلاق. لم أسجل أخطاء سكربت أو شيدر في جلسات الصور.

لإعادة التصوير على كل فرع من نسخة المشروع، غيّر المجلد والوسم والجودة والوقت والمدينة حسب الجدول. أضفت زاوية السطح في العالي بأمر `WOW_SPOT_POINTS` وإحداثياتها في ملف القياسات.

```sh
WOW_SPOT_ONLY=batha_n,plane_drop godot --path . --resolution 1280x720 --rendering-driver opengl3 --audio-driver Dummy --disable-vsync --fixed-fps 4 -- --wow-host --wow-seed=0 --wow-bots=0 --wow-map=riyadh --wow-time=noon --wow-gfx=2 --wow-phone-look --wow-spot-shots=/tmp/riyadh-noon,after
```
