# إعادة قياس بغداد على العالي

تراجع معدل العرض في العينة الأولى التي تزامنت مع الاختبارات، رغم انخفاض عدد الرسمات. أعدتُ فتح الماتش وحده بنفس الإعدادات والمدينة والزاوية والمبنى. سجّلتُ ثماني دفعات بالتناوب المتوازن، وقستُ 12 إطارًا في كل دفعة بعد 4 إطارات إحماء. تطابقت إحداثيات الكاميرا وبصمات مجسّمي الركام مع الاختبار الأول. توقفت محاكاة اللعبة بعد سبع ثوانٍ من بدء سقوط المبنى.

| الدفعة | النسخة | الرسمات | العناصر | زمن 12 إطارًا (ms) | زمن الإطار (ms) | إطار/ث |
|---|---|---|---|---|---|---|
| 1 | قبل | 387 | 1384566 | 16860.87 | 1405.07 | 0.712 |
| 2 | بعد | 382 | 1377953 | 15736.32 | 1311.36 | 0.763 |
| 3 | بعد | 382 | 1377953 | 15985.90 | 1332.16 | 0.751 |
| 4 | قبل | 387 | 1384566 | 17024.95 | 1418.75 | 0.705 |
| 5 | بعد | 382 | 1377953 | 15940.34 | 1328.36 | 0.753 |
| 6 | قبل | 387 | 1384566 | 17249.46 | 1437.45 | 0.696 |
| 7 | قبل | 387 | 1384566 | 16931.58 | 1410.97 | 0.709 |
| 8 | بعد | 382 | 1377953 | 16203.33 | 1350.28 | 0.741 |

| مقياس الماتش الثابت | قبل | بعد |
|---|---|---|
| زمن الإطار من مجموع 48 إطارًا (ms) | 1418.06 | 1330.54 |
| معدل الإطارات من مجموع الزمن | 0.705 | 0.752 |
| وسيط متوسطات الدفعات (ms) | 1414.86 | 1330.26 |

قد تختلف عدّادات المشهد الإجمالية بين تشغيلين مستقلين. في كل تشغيل على حدة انخفض الإجمالي بخمس رسمات و6,613 عنصر رسم. تطابقت بكسلات كل نسخة عند تكرارها في الدفعات الأربع. مصدر الزمن هو `Time.get_ticks_usec()` حول الانتظار لإشارة `RenderingServer.frame_post_draw`، مع قراءة الصور وحفظها خارج المؤقّت. بقيت نافذة العرض 1280×720 على Mesa llvmpipe. هذه العينة القصيرة لا تكفي لإثبات تحسّن أو تراجع على معالج رسومي حقيقي.

[المقارنة الأولى وصور المشهد](README.md) · [سطور القياس](frames.txt)

## تكرار القياس

استُخدمت تجهيزات [اختبار الماتش](probes.md) مع تبديل المقطع من سطر `var first: Image` حتى نهاية الإضافة بالمقطع التالي.

```gdscript
	var seen := {}
	var times := ["before","after","after","before","after","before","before","after"]
	for i in times.size():
		var tag:String=times[i]
		ref.visible=tag=="before"
		pile.visible=tag=="after"
		for k in 4:
			await RenderingServer.frame_post_draw
		var begin:=Time.get_ticks_usec()
		for k in 12:
			await RenderingServer.frame_post_draw
		var elapsed:=Time.get_ticks_usec()-begin
		var dc:=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var pr:=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var im:=get_viewport().get_texture().get_image()
		if not tag in seen:
			seen[tag]=im.get_data()
			im.save_png(_dir.path_join(tag+".png"))
		print("BATCH %d %s draws=%d primitives=%d frames=12 us=%d stable=%s" % [i,tag,dc,pr,elapsed,seen[tag]==im.get_data()])
	ref.queue_free()
	Engine.time_scale=1.0
	get_tree().paused=false
```
