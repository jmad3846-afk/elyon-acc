# إليون للمحاسبة

مشروع Flutter عربي موجّه للويب وأندرويد. الواجهة الأولية تستخدم Riverpod، ومخطط البيانات يبدأ بقاعدة Drift.

## تشغيل المشروع

```sh
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run -d chrome
```

لبناء APK:

```sh
flutter build apk
```

## التخزين حسب المنصة

Chrome يستخدم `MemoryAccountingStore` داخل ذاكرة التطبيق ولا يفتح قاعدة Drift أو يطلب ملفات WASM/worker؛ تنتهي البيانات عند إغلاق الجلسة. المنصات الأصلية تفتح Drift باسم `accounting_db` عبر `drift_flutter` وتخزن SQLite محلياً. ينشئ أول تشغيل الوحدات وتصنيف المصاريف التشغيلية.

## حالة التنفيذ

يشمل المشروع واجهة عربية RTL متجاوبة، قاعدة Drift وجداولها، عمليات معاملات الفواتير والسندات والموظفين والمصروفات والإيرادات، ومخزناً مؤقتاً في الذاكرة للويب. شاشة الإضافة الحالية تدعم الأشخاص والوحدات والمنتجات والفواتير والسندات والموظفين والمصروفات والإيرادات. خدمة PDF byte-based متاحة للفواتير وكشوف الحساب.

لتوليد Drift بعد تعديل الجداول:

```sh
dart run build_runner build --delete-conflicting-outputs
```

خدمة PDF تبحث عن `assets/fonts/Cairo-Regular.ttf` و`assets/fonts/Cairo-Bold.ttf`. لم يتوفر تنزيل ملفات الخط من بيئة التنفيذ الحالية؛ أضف هذين الملفين المرخصين إلى `assets/fonts/` قبل الاعتماد على تشكيل العربية في PDF.
