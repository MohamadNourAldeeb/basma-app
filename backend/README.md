# بصمة (Basma) — الواجهة الخلفية

خدمة FastAPI للتعرّف على الوجوه، مع PostgreSQL (pgvector) وRedis، وكلها تعمل عبر Docker Compose.
عقد الـ API المشترك مع تطبيق Flutter موجود في `openapi.json` (يُفتح في أي محرر OpenAPI مثل editor.swagger.io).

## التشغيل لأول مرة (Windows مع Docker Desktop)

1. ثبّت Docker Desktop وشغّله.
2. افتح PowerShell داخل مجلد `backend`.
3. انسخ `.env.example` إلى `.env` واملأ القيم التي تبدأ بـ `CHANGE_ME`، وضع كلمة مرور قوية في `INITIAL_ADMIN_PASSWORD` لإنشاء أول مشرف.
4. شغّل:
   ```powershell
   docker compose up -d --build
   ```
   أول تشغيل يأخذ عدة دقائق: بناء الصورة، ثم تنزيل نموذج `buffalo_l` (حوالي 280 ميغابايت) مع التحقق من بصمته SHA-256.
5. تحقق:
   ```powershell
   docker compose ps
   curl http://localhost:8000/api/v1/health
   ```
   يجب أن ترى `{"name":"Basma API","version":"1.0.0","status":"ok"}`.
6. سجّل الدخول من التطبيق بحساب المشرف: اسم المستخدم `INITIAL_ADMIN_USERNAME` وكلمة المرور `INITIAL_ADMIN_PASSWORD` من ملف `.env`. بعد أول دخول ناجح غيّر كلمة المرور من التطبيق، **واحذف قيمة `INITIAL_ADMIN_PASSWORD` من `.env`** (الحساب لا يُنشأ مرة أخرى طالما يوجد مستخدمون).

## ربط الموبايل بالسيرفر

- على نفس الشبكة: في إعدادات السيرفر داخل التطبيق اكتب `http://<عنوان IP للكمبيوتر>:8000` (اعرفه بالأمر `ipconfig`). قد يطلب Windows Firewall السماح للمنفذ 8000.
- عبر الإنترنت: استخدم HTTPS دائماً. اربط دومين بعنوان السيرفر، ثم في `.env` ضع `DOMAIN=...` و`API_BIND=127.0.0.1` و`FORWARDED_ALLOW_IPS=*`، وشغّل:
  ```bash
  docker compose --profile tls up -d
  ```
  Caddy يصدر شهادة HTTPS تلقائياً ويضيف HSTS. رابط السيرفر في التطبيق يصبح `https://<الدومين>`.

## أوامر مفيدة

| الأمر | الوظيفة |
|---|---|
| `docker compose logs -f api` | متابعة سجل السيرفر |
| `docker compose exec api python -m app.cli create-admin --username NAME --full-name "الاسم"` | إنشاء مشرف إضافي (كلمة المرور تُطلب بشكل مخفي) |
| `docker compose down` | إيقاف الخدمات (البيانات تبقى في الـ volumes) |
| `docker compose exec db pg_dump -U basma basma > backup.sql` | نسخة احتياطية لقاعدة البيانات (خزّنها مشفّرة) |

## مقارنة buffalo_l مع antelopev2 ومعايرة العتبة

ضع صوراً حقيقية في مجلد `eval-data` داخل `backend`: مجلد لكل شخص، وفيه 2 إلى 5 صور له (كلما زاد عدد الأشخاص كانت النتيجة أدق). ثم:
```powershell
docker compose run --rm --entrypoint python -v ${PWD}/eval-data:/eval:ro api scripts/evaluate_models.py --data /eval --models buffalo_l antelopev2
```
يطبع لكل نموذج: السرعة، توزيع التشابه لنفس الشخص ولأشخاص مختلفين، أفضل عتبة، وسطر `CALIBRATION=...` جاهز تضعه في `.env`.
للتبديل إلى antelopev2 ضع `MODEL_NAME=antelopev2` في `.env`، ثم **أعد رفع صور الأشخاص** لأن بصمات النموذجين لا تتوافق.

على صور تجريبية: buffalo_l حوالي 0.23 ثانية للصورة على CPU (4 أنوية)، وantelopev2 أبطأ بنحو 3 مرات. للتسريع: `USE_GPU=true` مع حزمة `onnxruntime-gpu` وبطاقة NVIDIA.

> **ترخيص:** كود InsightFace مرخّص MIT، لكن النماذج الجاهزة (buffalo_l وantelopev2) للاستخدام البحثي غير التجاري فقط. الاستخدام التجاري يحتاج ترخيصاً منهم أو نموذجاً آخر.

## الاختبارات

```powershell
docker compose exec db createdb -U basma basma_test
$env:INSTALL_DEV="true"; docker compose build api; docker compose up -d api
docker compose exec -e TEST_DATABASE_URL=postgresql+asyncpg://basma:<POSTGRES_PASSWORD>@db:5432/basma_test -e TEST_REDIS_URL=redis://:<REDIS_PASSWORD>@redis:6379/1 api python -m pytest -q -p no:cacheprovider
```
الاختبارات ترفض العمل على أي قاعدة لا ينتهي اسمها بـ `_test`. تغطي: الدخول والقفل وتدوير التوكن، الصلاحيات، فحص الملفات المرفوعة، البحث كاملاً، والسجل غير القابل للتعديل. اختبارات الوجوه الحقيقية تحتاج صوراً في `TEST_FACES_DIR` وإلا تُتخطّى.

## ما الذي تم في الأمان

- **الدخول:** كلمات المرور بـ Argon2id. توكن وصول JWT لمدة 15 دقيقة، وتوكن تجديد يتغيّر مع كل استخدام ويُخزَّن مُجزّأً (hash). إعادة استخدام توكن قديم تُلغي كل جلسات تلك السلسلة. لا توجد كلمة مرور افتراضية.
- **محاولات الدخول:** 5 في الدقيقة لكل IP، وقفل اسم المستخدم 15 دقيقة بعد 5 محاولات فاشلة. نفس الرسالة لاسم خاطئ أو كلمة مرور خاطئة، ونفس زمن الاستجابة تقريباً.
- **الصلاحيات:** تُفحص على السيرفر في كل مسار، والدور يُقرأ من قاعدة البيانات وليس من التوكن. إيقاف حساب أو تغيير دوره أو كلمة مروره يُلغي جلساته فوراً. الباحث يرى نتيجة بحثه فقط، وصورة الشخص فقط إذا ظهر له في بحث خلال 24 ساعة، والحقول المخفية تُحذف على السيرفر.
- **الرفع:** حد 8 ميغابايت، فحص نوع الملف من محتواه، حد لأبعاد الصورة ضد ملفات الضغط الخبيثة، إعادة ترميز الصورة (يحذف EXIF والبيانات المخفية)، أسماء ملفات عشوائية خارج أي مجلد عام، والصور لا تُقدَّم إلا عبر مسار يتطلب تسجيل الدخول. السيرفر لا يجلب روابط خارجية أبداً (لا SSRF).
- **المدخلات:** كل الطلبات عبر Pydantic مع رفض أي حقل غير معروف، واستعلامات SQL مُعاملة فقط، وحد أعلى للصفحات (100).
- **البيانات الحساسة:** البصمات (embeddings) لا تخرج من السيرفر أبداً. لا كلمات مرور ولا توكنات ولا بيانات شخصية في السجلات. صور البحث لا تُخزَّن. حذف الشخص يحذف صوره وبصماته نهائياً.
- **سجل التدقيق:** للإضافة فقط، ومحمي بـ trigger في قاعدة البيانات يمنع التعديل والحذف حتى من داخل القاعدة.
- **HTTP:** CORS مغلق افتراضياً، ترويسات أمان، رسائل خطأ عامة بالعربية بدون تفاصيل داخلية، حد لحجم الطلب، وتعطيل `/docs` في الإنتاج.
- **Docker:** المستخدم غير root، نظام ملفات للقراءة فقط، إسقاط كل الـ capabilities، `no-new-privileges`، قاعدة البيانات وRedis على شبكة داخلية بلا منافذ على الجهاز، كلمات السر من `.env` فقط، إصدارات صور مثبتة، وفحوص صحة.

## البنية

```
app/main.py          التطبيق والـ middleware
app/face.py          كشف الوجه + فحص الجودة + البصمة (InsightFace: detection + recognition فقط)
app/imaging.py       قراءة الصور بأمان وتخزينها
app/routers/         auth, users, groups, persons, search, admin (settings, stats, audit, health)
migrations/          مخطط قاعدة البيانات (Alembic)، فهرس HNSW على البصمات
scripts/             تنزيل النموذج مع التحقق، ومقارنة النماذج ومعايرة العتبة
tests/               اختبارات تكامل
```
