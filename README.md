# MS10

تطبيق تحميل فيديو وصوت لأندرويد، بواجهة عربية كاملة (مع إنجليزية)، تصميم داكن أنيق، وتحميل ذكي مع إيقاف مؤقت واستكمال.

## المميزات

- **روابط مباشرة** (mp4 / mp3 / m4a / webm ...) تتحمّل فورًا داخل التطبيق بدون أي سيرفر.
- **يوتيوب وتيك توك وإنستغرام وغيرها** عن طريق سيرفر MS10 المرافق (موجود في مجلد `server/`)، مع اختيار الجودة (فيديو أو صوت فقط).
- **إيقاف مؤقت واستكمال** من نفس النقطة، إلغاء، إعادة محاولة، وسجل تحميلات محفوظ.
- **حفظ تلقائي** في مجلد Downloads/MS10 على الجهاز، وفتح أو مشاركة الملف من التطبيق.
- **عربي أولًا** مع اتجاه RTL كامل، وزر تبديل فوري للإنجليزية.

## التشغيل (للمستخدم)

1. ثبّت ملف `MS10.apk` على جهاز أندرويد 10 أو أحدث.
2. الروابط المباشرة تعمل مباشرة.
3. لمواقع مثل يوتيوب: شغّل سيرفر MS10 (انظر قسم السيرفر) وضع عنوانه في الإعدادات.

## السيرفر

```bash
cd server
pip install -r requirements.txt
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

- متغيرات البيئة: `MS10_API_KEY` (اختياري، يُطلب في ترويسة X-Api-Key)، `MS10_DATA_DIR`، `MS10_JOB_TTL`.
- نقاط النهاية: `GET /api/health`، `POST /api/resolve`، `POST /api/jobs`، `GET/DELETE /api/jobs/{id}`، `GET /api/jobs/{id}/file` (يدعم Range).

## للمطورين

- التطبيق: Flutter 3.50 (Dart 3.14) — الكود في `lib/`، طبقة أندرويد الأصلية في `android/`.
- الاختبارات: `flutter test` (66 اختبارًا) و`cd server && python3 -m pytest` (6 اختبارات) و`python3 server/tests/test_e2e.py` (اختبار حقيقي كامل يحتاج إنترنت).
- البناء: `flutter build apk --release --target-platform android-arm64` (يحتاج CMake 3.22.1 من SDK).
- iOS: الكود يعمل على iOS، لكن بناء نسخة قابلة للتثبيت يحتاج جهاز Mac وحساب مطور Apple مدفوع.

## English

MS10 is an Android video/audio downloader: Arabic-first RTL UI with an English toggle, direct-link downloads, server-backed YouTube/TikTok extraction with quality selection, pause/resume/cancel/retry, and automatic saving to Downloads/MS10. See `docs/` for the full project documentation.
