<div dir="rtl">

# بصمة (Basma)

**نظام للتعرّف على الوجوه: سيرفر FastAPI وتطبيق Flutter واحد للمشرف والباحث.**

المشرف يسجّل الأشخاص (بياناتهم مع 3 إلى 5 صور للوجه)، والمستخدم المصرّح له يرفع صورة أو يلتقطها بالكاميرا، فيرجع السيرفر أقرب شخص مسجّل مع نسبة التطابق.

![لقطات من التطبيق](docs/screens-preview.png)

[English below ↓](#english)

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

### 1. السيرفر

المتطلبات: Docker Desktop (أو Docker مع Compose على Linux).

```bash
cd backend
cp .env.example .env        # ثم املأ القيم التي تبدأ بـ CHANGE_ME وضع INITIAL_ADMIN_PASSWORD
docker compose up -d --build
curl http://localhost:8000/api/v1/health
```

أول تشغيل يأخذ عدة دقائق لأنه ينزّل نموذج الوجه (حوالي 280 ميغابايت) ويتحقق من بصمته. يُنشأ أول مشرف من `INITIAL_ADMIN_USERNAME` و`INITIAL_ADMIN_PASSWORD` في `.env` عندما تكون قاعدة البيانات فارغة؛ لا توجد كلمة مرور افتراضية. بعد أول دخول غيّر كلمة المرور واحذف قيمتها من `.env`.

للتشغيل عبر الإنترنت مع HTTPS تلقائي (Caddy) وكل التفاصيل: [`backend/README.md`](backend/README.md).

### 2. التطبيق

المتطلبات: Flutter 3.38 أو أحدث، وAndroid SDK لنسخة APK، وVisual Studio 2022 (Desktop development with C++) لنسخة Windows.

```bash
cd mobile
flutter pub get
flutter test
flutter run                  # على جهاز أو محاكي
```

من شاشة الدخول افتح إعدادات السيرفر واكتب العنوان، مثلاً `http://<IP-الكمبيوتر>:8000` على نفس الشبكة، أو `https://<الدومين>` عبر الإنترنت.

للبناء والتوقيع والإصدارات: [`mobile/README.md`](mobile/README.md).

### 3. البناء على GitHub Actions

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

Then set the server URL from the login screen's server settings. There are no default credentials: the first admin is created from `INITIAL_ADMIN_USERNAME` and `INITIAL_ADMIN_PASSWORD` in `.env`, or with `python -m app.cli create-admin`.

## Security highlights

Argon2id passwords, 15-minute JWTs with rotating hashed refresh tokens, server-side RBAC with object-level checks, Redis rate limiting and lockout, strict upload validation with re-encoding and EXIF stripping, no remote URL fetching, embeddings never leave the server, append-only audit log, closed CORS, non-root read-only containers, and secure token storage on the device. See [`backend/README.md`](backend/README.md) and [`mobile/README.md`](mobile/README.md) for the full list.

## License note

The pretrained InsightFace models are licensed for **non-commercial research use only**. Commercial use requires a license from InsightFace or a different model. Only enroll people who have consented, and follow your local data protection laws.
