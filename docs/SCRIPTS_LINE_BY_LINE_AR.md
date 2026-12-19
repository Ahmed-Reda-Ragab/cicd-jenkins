# شرح السكربتات ببساطة وبالمصري

الفولدر فيه سكربتين:

- `setup-host.sh`: بيجهز Docker على Ubuntu.
- `nexus-init.sh`: بيجهز Nexus ويحضر حساب Jenkins.

الأرقام تحت هي أرقام الأسطر في الملفات.

---

## الأول: `setup-host.sh`

الكود ده بيثبت Docker وDocker Compose على Ubuntu.

| السطر | بيعمل إيه |
|---|---|
| 1 | `#!/usr/bin/env bash` — بيقول إن الملف يتشغل بـ Bash. |
| 4 | `set -euo pipefail` — لو حصل غلطة يوقف السكربت مباشرة. |
| 6–9 | يتأكد إن السكربت شغال بـ `sudo`. لو لأ، يطلب مننا نستخدم الأمر ده: `sudo bash scripts/setup-host.sh`. |
| 11 | يحدث قائمة البرامج المتاحة في Ubuntu. |
| 12 | ينزل الأدوات الأساسية: شهادة الأمان، Curl، وGPG. |
| 14 | ينشئ فولدر لمفاتيح البرامج. |
| 15 | ينزل مفتاح Docker الرسمي من موقع Docker. |
| 16 | يخلي مفتاح Docker قابل للقراءة. |
| 18 | يجيب معلومات إصدار Ubuntu من الملف `/etc/os-release`. |
| 19–20 | بيضيف مستودع Docker الرسمي حسب معمارية الجهاز وإصدار Ubuntu. |
| 22 | يحدث قائمة البرامج تاني بعد ما ضفنا مستودع Docker. |
| 23 | ينزل Docker Engine وDocker Compose والأدوات اللي Docker محتاجها. |
| 25 | يشغل Docker دلوقتي ويخليه يشتغل أوتوماتيك مع تشغيل الكمبيوتر. |
| 28–31 | لو السكربت اتشغل بـ `sudo`، يضيف المستخدم الأصلي لمجموعة `docker` عشان يقدر يستخدم Docker من غير sudo. بعده لازم يعمل Logout وبعدين Login تاني. |
| 33 | يعرض إصدار Docker للتأكد إنه اتثبت صح. |
| 34 | يعرض إصدار Docker Compose للتأكد إنه اشتغل صح. |

### قبل التشغيل

شغله من فولدر `part1-cicd` كده:

```bash
sudo bash scripts/setup-host.sh
```

بعده اعمل Logout وLogin، وجرب:

```bash
docker --version
docker compose version
```

---

## التاني: `nexus-init.sh`

السكربت ده بيجهز Nexus بدل ما نعمل الإعداد كله يدويًا من الواجهة.

أولاً نحط الباسوردات في ملف `.env`:

```bash
cp .env.example .env
nano .env
```

بعدها نحمل المتغيرات ونشغل السكربت:

```bash
set -a
source .env
set +a
bash scripts/nexus-init.sh
```

| السطر | بيعمل إيه |
|---|---|
| 1 | `#!/usr/bin/env bash` — بيشغل الملف بـ Bash. |
| 15 | `set -euo pipefail` — لو حصل غلطة يوقف السكربت على طول. |
| 17 | بيحدد عنوان Nexus؛ الافتراضي هو `http://localhost:8081`. |
| 18 | بيحدد اسم حاوية Nexus؛ الافتراضي هو `nexus`. |
| 19 | يتأكد إن `NEXUS_NEW_ADMIN_PASSWORD` موجود في متغيرات البيئة. |
| 20 | يتأكد إن `NEXUS_CI_PASSWORD` موجود في متغيرات البيئة. |
| 22–27 | يستنى Nexus يقوم ويكون جاهزًا. بيعمل لحد 60 محاولة، كل محاولة قبلها ينتظر 5 ثواني. لو Nexus ما قامش، يوقف السكربت. |
| 30 | يحاول يقرأ الباسورد المؤقت اللي Nexus عمله عند أول تشغيل. |
| 31–34 | لو الباسورد المؤقت موجود، بيستخدمه للدخول ويغيّر باسورد حساب `admin` للباسورد الجديد اللي في `.env`. |
| 36 | يخزن الباسورد الجديد عشان السكربت يستخدمه في الطلبات الجاية. |
| 38–48 | يفتح إعداد Docker في Nexus ويضيف نوع تسجيل الدخول اسمه `DockerToken` لو مش موجود. ده بيخلي Docker يعرف يسجل دخول ويستلم token. |
| 50–62 | يفحص هل المستودع `docker-hosted` موجود. لو موجود ما يعملش حاجة، ولو مش موجود ينشئه ويخلي Docker Registry شغال على المنفذ `5000`. |
| 64–74 | ينشئ دور اسمه `docker-pusher`. الدور ده عنده صلاحية يرفع ويحمل صور Docker من المستودع `docker-hosted` بس. |
| 75–87 | يتأكد إن حساب Jenkins اسمه `jenkins-ci` موجود. لو مش موجود ينشئه ويسنده لدور `docker-pusher`. |
| 89–90 | يطبع سطر فاضي ويقول إن الإعداد خلص، ويعرض عنوان Registry وحساب Jenkins. |

---

## المتغيرات المطلوبة

في ملف `.env` لازم يكون عندنا:

```text
NEXUS_NEW_ADMIN_PASSWORD=الباسورد-الجديد-بتاع-admin
NEXUS_CI_PASSWORD=الباسورد-بتاع-jenkins-ci
```

فيهم اثنين اختياريين:

```text
NEXUS_URL=http://localhost:8081
NEXUS_CONTAINER=nexus
```

- `NEXUS_NEW_ADMIN_PASSWORD`: الباسورد الجديد لحساب مدير Nexus.
- `NEXUS_CI_PASSWORD`: الباسورد لحساب Jenkins.
- `NEXUS_URL`: عنوان Nexus؛ لو معتش متغير، السكربت يستخدم عنوان الـ localhost.
- `NEXUS_CONTAINER`: اسم حاوية Nexus؛ لو معتش متغير، الاسم الافتراضي هو `nexus`.

---

## الخلاصة

```text
setup-host.sh
  ينزل Docker
  يشغل Docker
  يدي المستخدم صلاحية Docker

nexus-init.sh
  يستنى Nexus
  يغيّر باسورد admin
  يفعل Docker login
  ينشئ docker-hosted على المنفذ 5000
  ينشئ حساب Jenkins بدور صلاحيات محدود
```
