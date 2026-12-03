<div dir="rtl">

# بصمة (Basma)

**نظام للتعرّف على الوجوه: سيرفر FastAPI وتطبيق Flutter واحد للمشرف والباحث.**

المشرف يسجّل الأشخاص (بياناتهم مع 3 إلى 5 صور للوجه)، والمستخدم المصرّح له يرفع صورة أو يلتقطها بالكاميرا، فيرجع السيرفر أقرب شخص مسجّل مع نسبة التطابق.

![لقطات من التطبيق](docs/screens-preview.png)

[English below ↓](#english)

## التحميل

[![تحميل APK](https://img.shields.io/badge/%D8%AA%D8%AD%D9%85%D9%8A%D9%84-APK%20%D9%84%D8%A3%D9%86%D8%AF%D8%B1%D9%88%D9%8A%D8%AF-2ea44f?style=for-the-badge&logo=android)](https://github.com/MohamadNourAldeeb/basma-app/releases/latest)

نزّل آخر نسخة من التطبيق لأندرويد من صفحة [Releases](https://github.com/MohamadNourAldeeb/basma-app/releases/latest). التطبيق يحتاج سيرفر بصمة شغّال، وطريقة تشغيله وربطه بالتطبيق موجودة تحت.

## المزايا

- **تطبيق واحد بدورين:** الباحث يرى 3 تبويبات (بحث، سجلّي، حسابي) والمشرف 5 (الرئيسية، الأشخاص، بحث، السجل، المزيد) ومنها إدارة المستخدمين وسجل التدقيق والإعدادات. الواجهة عربية بالكامل، اتجاه RTL، ثيم داكن وخط Cairo.
- **تعرّف دقيق على الوجه:** نموذج InsightFace `buffalo_l` (كشف + بصمة 512 بُعد)، تخزين البصمات في PostgreSQL مع pgvector وفهرس HNSW، ونسبة تطابق معايَرة.
- **فحص جودة عند التسجيل:** وجه واحد فقط، حجم أدنى، فحص الضبابية وزاوية الوجه، وتنبيه للصور المكررة.
- **سيرفر قابل للتغيير من داخل التطبيق:** حفظ أكثر من سيرفر واختبار الاتصال قبل الاستخدام.
- **مساعد ذكي اختياري (Groq):** للقراءة فقط، المفتاح يُحفظ على الجهاز، ولا تُرسل له صور الوجوه أو البصمات أبداً.
- **أمان مبني من البداية:** تفاصيله في [قسم الأمان](#الأمان).

## البنية

```text
┌──────────────────────┐   HTTPS / JSON    ┌───────────────────────────┐
│  Flutter app          │ ───────────────▶ │  FastAPI (/api/v1)         │
│  Android · Windows    │                  │  InsightFace (CPU / GPU)   │
└──────────────────────┘                   ├─────────────┬─────────────┤
                                           │ PostgreSQL  │   Redis     │
                                           │ + pgvector  │ rate limits │
                                           └─────────────┴─────────────┘
```

| المجلد | المحتوى |
|---|---|
| [`backend/`](backend) | سيرفر FastAPI مع PostgreSQL (pgvector) وRedis، يعمل كاملاً عبر Docker Compose. فيه الاختبارات وملف `openapi.json`. |
| [`mobile/`](mobile) | تطبيق Flutter (Android وWindows). |
| [`docs/api-contract.md`](docs/api-contract.md) | عقد الـ API المشترك بين السيرفر والتطبيق. |
| [`docs/design/index.html`](docs/design/index.html) | التصميم المعتمد للشاشات الـ 14 ونظام الألوان. افتحه بالمتصفح. |
| [`.github/workflows/build.yml`](.github/workflows/build.yml) | بناء APK ونسخة Windows تلقائياً على GitHub Actions. |

## التشغيل السريع

### 1. تشغيل السيرفر محلياً (Windows)

**المتطلبات:** [Docker Desktop](https://www.docker.com/products/docker-desktop/) مثبّت وشغّال، وحوالي 3 غيغابايت مساحة فارغة. على Linux يكفي Docker مع Compose.

1. افتح PowerShell داخل مجلد `backend`:
   ```powershell
   cd backend
   copy .env.example .env
   ```
2. ولّد كلمات سر عشوائية. نفّذ هذا الأمر ثلاث مرات وانسخ كل ناتج:
   ```powershell
   docker run --rm python:3.12-slim python -c "import secrets; print(secrets.token_urlsafe(48))"
   ```
3. افتح `.env` بأي محرر نصوص وعدّل هذه القيم:
   ```ini
   POSTGRES_PASSWORD=<الناتج الأول>
   REDIS_PASSWORD=<الناتج الثاني>
   JWT_SECRET=<الناتج الثالث>
   INITIAL_ADMIN_USERNAME=admin
   INITIAL_ADMIN_PASSWORD=<كلمة مرور قوية للمشرف، 10 أحرف على الأقل>
   ```
4. شغّل السيرفر:
   ```powershell
   docker compose up -d --build
   ```
   أول تشغيل يأخذ عدة دقائق: بناء الصورة ثم تنزيل نموذج الوجه (حوالي 280 ميغابايت) مع التحقق من بصمته.
5. تأكد أنه شغّال:
   ```powershell
   docker compose ps
   curl.exe http://localhost:8000/api/v1/health
   ```
   يجب أن ترى `{"name":"Basma API","version":"1.0.0","status":"ok"}`.

يُنشأ أول مشرف من `INITIAL_ADMIN_USERNAME` و`INITIAL_ADMIN_PASSWORD` عندما تكون قاعدة البيانات فارغة، ولا توجد كلمة مرور افتراضية. بعد أول دخول غيّر كلمة المرور من التطبيق واحذف قيمة `INITIAL_ADMIN_PASSWORD` من `.env`.

| الأمر | الوظيفة |
|---|---|
| `docker compose logs -f api` | متابعة سجل السيرفر |
| `docker compose down` | إيقاف السيرفر (البيانات تبقى محفوظة) |
| `docker compose up -d` | تشغيله مرة أخرى |

### 2. ربط التطبيق بالسيرفر

1. اعرف عنوان IP للكمبيوتر الذي يعمل عليه السيرفر: نفّذ `ipconfig` وخذ قيمة `IPv4 Address` (مثلاً `192.168.1.20`).
2. تأكد أن الموبايل متصل بنفس شبكة الواي فاي.
3. افتح التطبيق، ومن شاشة الدخول اضغط على **إعدادات السيرفر**، واكتب:
   ```text
   http://192.168.1.20:8000
   ```
   (ضع عنوان جهازك بدل الرقم). اضغط **اختبار الاتصال** ثم احفظ.
4. سجّل الدخول باسم المشرف وكلمة المرور من `.env`.

**إذا فشل الاتصال:**
- افتح `http://<IP-الكمبيوتر>:8000/api/v1/health` من متصفح الموبايل. إذا لم يفتح، فجدار الحماية يمنع المنفذ. افتح PowerShell كمسؤول ونفّذ:
  ```powershell
  New-NetFirewallRule -DisplayName "Basma API" -Direction Inbound -Protocol TCP -LocalPort 8000 -Action Allow -Profile Private
  ```
  وتأكد أن شبكة الواي فاي معرّفة في Windows كشبكة **Private**.
- تأكد أن `API_BIND=0.0.0.0` في `.env`.
- على محاكي أندرويد استخدم العنوان `http://10.0.2.2:8000`.

للتشغيل عبر الإنترنت مع HTTPS تلقائي (Caddy) وكل التفاصيل: [`backend/README.md`](backend/README.md).

### 3. بناء التطبيق من الكود (اختياري)

المتطلبات: Flutter 3.38 أو أحدث، وAndroid SDK لنسخة APK، وVisual Studio 2022 (Desktop development with C++) لنسخة Windows.

```bash
cd mobile
flutter pub get
flutter test
flutter run                  # على جهاز أو محاكي
```

للبناء والتوقيع والإصدارات: [`mobile/README.md`](mobile/README.md).

### 4. البناء على GitHub Actions

ملف [`build.yml`](.github/workflows/build.yml) يبني APK ونسخة Windows عند تشغيله يدوياً من تبويب Actions أو عند دفع tag يبدأ بـ `v`. لتوقيع الـ APK أضف السرّين `ANDROID_KEYSTORE_B64` و`ANDROID_KEY_PROPERTIES` في إعدادات المستودع؛ بدونهما تُبنى نسخة غير موقّعة.

## الأمان

**السيرفر**
- كلمات المرور بـ Argon2id، توكن وصول JWT لمدة 15 دقيقة وتوكن تجديد دوّار مخزّن كـ hash، وإعادة استخدام توكن قديم تلغي الجلسة كاملة.
- صلاحيات تُفحص على السيرفر في كل مسار، والباحث لا يرى إلا سجله ونتائجه، والحقول المخفية تُحذف على السيرفر.
- حدود معدل عبر Redis: الدخول 5 بالدقيقة مع قفل مؤقت، والبحث 30 بالدقيقة.
- الرفع: حد 8 ميغابايت، فحص نوع الملف من محتواه، إعادة ترميز الصورة وحذف EXIF، أسماء عشوائية خارج أي مجلد عام. السيرفر لا يجلب روابط خارجية أبداً.
- البصمات لا تخرج من السيرفر، ولا بيانات شخصية أو توكنات في السجلات، وصور البحث لا تُخزَّن. سجل التدقيق للإضافة فقط ومحمي بـ trigger في القاعدة.
- Docker: مستخدم غير root، نظام ملفات للقراءة فقط، قاعدة البيانات وRedis على شبكة داخلية، والأسرار من `.env` فقط.

**التطبيق**
- التوكنات ومفتاح Groq في `flutter_secure_storage` فقط، ولا أسرار في الكود.
- لا يُعطَّل التحقق من شهادات TLS أبداً، وتحذير عند استخدام `http://` مع سيرفر عام.
- الصور تُصغَّر وتُزال منها بيانات الموقع قبل الرفع، ولا تُحفظ صور البحث على القرص.
- منع لقطات الشاشة في شاشات النتائج وملفات الأشخاص على أندرويد، ونسخة الإصدار مبنية مع obfuscation.

## ملاحظة الترخيص

نماذج InsightFace الجاهزة (`buffalo_l` و`antelopev2`) مرخّصة **للاستخدام البحثي غير التجاري فقط**. الاستخدام التجاري يحتاج ترخيصاً من InsightFace أو نموذجاً بديلاً. استخدم النظام فقط على أشخاص وافقوا على تسجيل صورهم، ووفق قوانين حماية البيانات في بلدك.

</div>

---

<a id="english"></a>

# Basma (English)

**A face recognition system: a FastAPI server and a single Flutter app for admins and searchers.**

An admin enrolls people (details plus 3 to 5 face photos). An authorized user uploads or captures a photo, and the server returns the closest enrolled person with a match percentage. The UI is Arabic (RTL) with a dark theme.

## Stack

- **Backend:** FastAPI, PostgreSQL + pgvector (HNSW index), Redis, InsightFace `buffalo_l` (detection + recognition only), Alembic, Docker Compose, optional Caddy for automatic HTTPS.
- **App:** Flutter for Android and Windows, role-based navigation, server URL configurable in the app, optional read-only Groq assistant.
- **Contract:** [`docs/api-contract.md`](docs/api-contract.md) and [`backend/openapi.json`](backend/openapi.json).

## Download

Get the latest Android APK from [Releases](https://github.com/MohamadNourAldeeb/basma-app/releases/latest).

## Quick start

```bash
# Server
cd backend
cp .env.example .env         # fill in every CHANGE_ME value and INITIAL_ADMIN_PASSWORD
docker compose up -d --build
curl http://localhost:8000/api/v1/health

# App
cd ../mobile
flutter pub get
flutter run
```

Then, on a phone on the same Wi-Fi, open the server settings from the login screen and enter `http://<PC-IPv4>:8000` (find it with `ipconfig`; allow TCP 8000 in Windows Firewall if needed). There are no default credentials: the first admin is created from `INITIAL_ADMIN_USERNAME` and `INITIAL_ADMIN_PASSWORD` in `.env`, or with `python -m app.cli create-admin`.

## Security highlights

Argon2id passwords, 15-minute JWTs with rotating hashed refresh tokens, server-side RBAC with object-level checks, Redis rate limiting and lockout, strict upload validation with re-encoding and EXIF stripping, no remote URL fetching, embeddings never leave the server, append-only audit log, closed CORS, non-root read-only containers, and secure token storage on the device. See [`backend/README.md`](backend/README.md) and [`mobile/README.md`](mobile/README.md) for the full list.

## License note

The pretrained InsightFace models are licensed for **non-commercial research use only**. Commercial use requires a license from InsightFace or a different model. Only enroll people who have consented, and follow your local data protection laws.
