# دليل إعداد Jenkins Pipelines للمشروع

المشروع متقسم لثلاث خدمات مستقلة: **Database** و**Backend** و**Frontend**. لكل خدمة Jenkinsfile وCompose file منفصلين. مش مطلوب تعمل build أو تشغّل التطبيق يدويًا على جهازك؛ البناء والنشر بيتموا من Jenkins.

> أوامر إعداد البنية الأساسية بتتنفذ على جهاز/VM الـCI اللي عليه Docker وJenkins. أوامر إعداد Jenkins بتتنفذ من واجهة Jenkins.

## 1. تجهيز البنية الأساسية

المتطلبات: Ubuntu 22.04/24.04 وDocker Compose، والمنافذ `80`, `8080`, `8081`, `5000`, `50000`, `3306`, `8000` تكون متاحة.

```bash
sudo bash scripts/setup-host.sh
cp .env.example .env
```

عدّل `NEXUS_NEW_ADMIN_PASSWORD` و`NEXUS_CI_PASSWORD` في `.env` لقيم قوية، ثم شغّل Jenkins وNexus وNginx:

```bash
docker compose -f infra/docker-compose.yml up -d --build
set -a; source .env; set +a
bash scripts/nexus-init.sh
```

السكريبت بيجهّز Registry اسمه `docker-hosted` على `localhost:5000` ومستخدم Nexus اسمه `jenkins-ci`. لا ترفع `.env` إلى GitHub.

## 2. إضافة Jenkins Credentials

افتح Jenkins على `http://localhost:8080`، وخد كلمة المرور الأولية بالأمر:

```bash
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

بعد الإعداد الأولي، أضف القيم دي في **Manage Jenkins → Credentials → Global**:

| النوع | ID | القيمة |
|---|---|---|
| Username with password | `ci-user` | اسم المستخدم `jenkins-ci` وكلمة مرور Nexus |
| Secret text | `app-db-password` | كلمة مرور مستخدم التطبيق في MySQL |
| Secret text | `mysql-root-password` | كلمة مرور root في MySQL |

استخدم قيم hex عشوائية وثابتة لكلمتي مرور قاعدة البيانات (مثل `openssl rand -hex 24`)؛ الـvolume دائم، وتغيير Jenkins Credential وحده لا يغيّر كلمة المرور المسجلة داخل MySQL.

## 3. إنشاء 3 Jenkins jobs مستقلة

أنشئ ثلاثة عناصر من نوع **Pipeline**. في كل عنصر اختَر **Pipeline script from SCM** واستخدم نفس Repository URL والفرع، مع Script Path مختلف:

| اسم الـJob | Script Path | الترتيب |
|---|---|---|
| `task-manager-database` | `database/Jenkinsfile` | الأول |
| `task-manager-backend` | `backend/Jenkinsfile` | بعد قاعدة البيانات |
| `task-manager-frontend` | `frontend/Jenkinsfile` | بعد الـBackend |

إعدادات SCM:

- Repository URL: `https://github.com/Ahmed-Reda-Ragab/cicd-jenkins.git`.
- Branch: `*/master` (أو اسم الفرع الفعلي عندك).
- Script Path: حسب الجدول.

استخدم `https://github.com/Ahmed-Reda-Ragab/cicd-jenkins.git` كرابط الريبو، وعطّل الـJob القديم اللي كان بيستخدم `Jenkinsfile` من الجذر. لو الـinfra شغالة بالإعداد القديم، حدّث نسخة الريبو على Docker host واعمل reload للـNginx بـ`docker exec nginx nginx -s reload`. احفظ الـJobs الجديدة، وبعدها شغّلهم بالترتيب من **Build Now**. كل Job مستقل؛ قاعدة البيانات تستخدم `mysql:8.0` الرسمية ولا تبني صورة مخصصة. الـDatabase Pipeline تطبّق `database/init.sql` بطريقة قابلة لإعادة التشغيل.

## 4. التحقق من النشر

- الواجهة: `http://localhost/`
- الـAPI: `http://localhost:8000/`
- Swagger: `http://localhost:8000/docs`
- MySQL: `localhost:3306`
- فحص صحة الـAPI: `curl http://localhost:8000/health`

Nginx يوجّه `/` للـFrontend و`/api/` و`/health` للـBackend. الـAPI وقاعدة البيانات مربوطان على `127.0.0.1` في المضيف.

## ليه فحص الـAPI بيتصل بقاعدة البيانات؟

الـBuild والـunit tests مش محتاجين MySQL؛ الاختبارات بتستخدم إعدادات وهمية، وCredentials قاعدة البيانات موجودة فقط في مراحل النشر والاسترجاع.  
`/health/live` بيتأكد إن عملية الـAPI شغالة من غير اتصال بقاعدة البيانات، وده اللي بيستخدمه Docker. أما `/health` فهو readiness check وينفّذ `SELECT 1` على MySQL. Jenkins بيناديه بعد النشر عشان يتأكد إن التطبيق وقاعدة البيانات شغالين مع بعض؛ ده متوقع ومفيد، لكنه مش جزء من Build الـimage.

## مشاكل شائعة

| المشكلة | الحل |
|---|---|
| `permission denied` على `docker.sock` | تأكد إن Jenkins يعمل كمستخدم root وإن `/var/run/docker.sock` معمول له mount |
| `unauthorized` أثناء push/pull | راجع Docker Bearer Token Realm وCredential `ci-user` في Jenkins |
| `network devops-net not found` | شغّل `infra/docker-compose.yml` على جهاز الـCI أولًا |
| Backend health check بيفشل | شغّل Database Pipeline أولًا، وراجع Logs `task-manager-db` |
| Nginx بيرجع 502 | تأكد إن Backend وFrontend jobs نجحوا وإن الحاويتين شغالتين |
| `Database unavailable` | راجع ثبات `app-db-password` و`mysql-root-password` وحالة MySQL |

