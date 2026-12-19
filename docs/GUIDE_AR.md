# دليل التنفيذ خطوة بخطوة – Part 1 (بالعربي)

الدليل ده هو اللي تمشي عليه من الصفر لحد الـ screenshots. كل الملفات موجودة جاهزة في الـ repo، شغلك إنك تشغّلها وتظبط الإعدادات اللي بتتعمل من الـ UI.

> **مهم:** كل الأوامر في الدليل بتتنفذ من جوه فولدر `part1-cicd/` (`cd part1-cicd`)، ما عدا أوامر `git` فبتتنفذ من جذر الـ repo.

> **قبل ما تبدأ:** الـ deadline بتاع التسك كان الإثنين 14 ديسمبر. ابعت للمسؤول إيميل قصير تعتذر فيه وتحدد ميعاد تسليم قريب، وسلّم Part 1 وانت بتكمل Part 2.

---

## 0. المتطلبات

- Ubuntu 22.04 أو 24.04 (VM أو جهاز حقيقي): 2 CPU وRAM 4GB أو أكتر ومساحة 20GB.
- بورتات فاضية: `80` و `8080` و `8081` و `5000` و `50000`.
- حساب GitHub.

لو بتستخدم VirtualBox/VMware اعمل الشبكة Bridged أو NAT مع port forwarding عشان تفتح الـ UI من المتصفح.

---

## 1. تنصيب Docker

```bash
sudo bash scripts/setup-host.sh
# اعمل logout ودخول تاني، وبعدين:
docker --version
docker compose version
docker run --rm hello-world
```

---

## 2. تجهيز الـ repo على GitHub

1. اعمل repo جديد على GitHub (اسمه مثلاً `devops-assessment`)، **Public** عشان Jenkins يسحبه من غير credentials.
2. من **جذر الـ repo** (الفولدر اللي فيه `part1-cicd` و `part2-moodle`):

```bash
git init -b main
git add .
git commit -m "Initial commit: CI/CD environment and pipeline"
git remote add origin https://github.com/<USERNAME>/devops-assessment.git
git push -u origin main
```

3. قبل الـ push اتأكد إن مفيش أسرار:

```bash
git status --short | grep -i "\.env$" || echo "no .env staged (good)"
git grep -nEi "password|secret|token" -- . ':!*.md' ':!*.example' ':!*nexus-init.sh' ':!*install-moodle.sh' ':!*verify-moodle.sh' ':!*package-lock.json'
```

الأمر التاني المفروض يرجّع سطور `NEXUS_CREDS_PSW` في الـ Jenkinsfile بس (دي أسماء متغيرات مش باسوردات).

---

## 3. تشغيل Jenkins و Nexus و Nginx

```bash
docker compose -f infra/docker-compose.yml up -d --build
docker compose -f infra/docker-compose.yml ps
```

أول build لـ Jenkins بياخد كام دقيقة. Nexus بياخد 2-3 دقايق يقوم، تابعه بـ:

```bash
docker logs -f nexus     # استنى لحد "Started Sonatype Nexus OSS"
```

---

## 4. إعداد Nexus

### الطريقة (أ): بالسكريبت

```bash
cp .env.example .env
nano .env                 # غيّر الباسوردين
set -a; source .env; set +a
bash scripts/nexus-init.sh
```

السكريبت بيغيّر باسورد الـ admin، ويفعّل Docker Bearer Token Realm، ويعمل الـ repo `docker-hosted` على بورت 5000، ويعمل user اسمه `jenkins-ci` بصلاحيات على الـ repo ده بس.

### الطريقة (ب): من الـ UI (لو السكريبت فشل)

1. افتح `http://localhost:8081`.
2. الباسورد الأولي:
   ```bash
   docker exec nexus cat /nexus-data/admin.password
   ```
3. سجّل دخول بـ `admin` وكمّل الـ wizard وغيّر الباسورد.
4. **Settings (الترس) ← Security ← Realms**: انقل **Docker Bearer Token Realm** لعمود Active واعمل Save.
5. **Repository ← Repositories ← Create repository ← docker (hosted)**:
   - Name: `docker-hosted`
   - فعّل **HTTP** واكتب البورت `5000`
   - **Allow redeploy** في Deployment policy (عشان tag الـ `latest`)
   - Create repository.
6. (اختياري لكن أحسن) **Security ← Users ← Create local user**: اعمل `jenkins-ci` وادّيله role فيه صلاحيات الـ repo ده. أو استخدم `admin` لو مستعجل.

### اختبار سريع

```bash
docker login localhost:5000 -u jenkins-ci      # هيطلب الباسورد
```

لازم يرد `Login Succeeded`.

> لو بتستخدم عنوان غير `localhost` للـ registry (زي IP الـ VM)، لازم تضيفه في `/etc/docker/daemon.json`:
> ```json
> { "insecure-registries": ["192.168.1.50:5000"] }
> ```
> وبعدين `sudo systemctl restart docker`، وتغيّر `REGISTRY` في الـ Jenkinsfile و `REGISTRY` في compose.

---

## 5. إعداد Jenkins

1. الباسورد الأولي:
   ```bash
   docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
   ```
2. افتح `http://localhost:8080` ← الصق الباسورد ← **Install suggested plugins** ← اعمل admin user.
3. **Manage Jenkins ← Credentials ← System ← Global credentials ← Add Credentials**:
   - Kind: **Username with password**
   - Username: `jenkins-ci`
   - Password: باسورد الـ Nexus user
   - ID: **`nexus-docker-creds`** (لازم نفس الاسم بالظبط)
4. **New Item** ← اسم `demo-app-pipeline` ← **Pipeline** ← OK.
5. في Pipeline:
   - Definition: **Pipeline script from SCM**
   - SCM: **Git**
   - Repository URL: `https://github.com/<USERNAME>/devops-assessment.git`
   - Branch: `*/main`
   - Script Path: **`part1-cicd/Jenkinsfile`** (الـ Jenkinsfile جوه الفولدر مش في الجذر)
6. Save ← **Build Now**.

لو الـ stage view مش ظاهر: ثبّت plugin اسمه **Pipeline: Stage View** من Manage Jenkins ← Plugins.

---

## 6. اتأكد إن كل حاجة شغالة

```bash
curl http://localhost/health        # {"status":"UP","version":"1",...}
curl http://localhost/api/info
docker ps                           # لازم تشوف jenkins, nexus, nginx, demo-app
```

افتح `http://localhost/` في المتصفح: هتلاقي الصفحة وعليها رقم الـ build.

اثبت إن الـ image جاية من Nexus: افتح Nexus ← **Browse ← docker-hosted** وهتلاقي `devops-demo-app` بالـ tags. وفي لوج الـ Deploy stage هتلاقي `docker compose pull` بيسحب من `localhost:5000`.

جرّب كمان build تاني (غيّر سطر في `part1-cicd/app/server.js` واعمل push وBuild Now) وشوف رقم الـ version اتغيّر في الصفحة. ده بيثبت إن الـ CI/CD شغال فعلاً.

---

## 7. الـ Screenshots المطلوبة

احفظهم في `part1-cicd/docs/screenshots/` (الأول لحد التالت)، وصورة الـ Moodle في `part2-moodle/docs/screenshots/`:

| الملف | اللقطة |
|---|---|
| `01-jenkins-pipeline-success.png` | Stage View وكل الـ stages خضرا (أو Blue Ocean / Console Output في آخره `Finished: SUCCESS`) |
| `02-nexus-docker-image.png` | Nexus ← Browse ← docker-hosted وظاهر الـ image والـ tags |
| `03-app-via-nginx.png` | المتصفح على `http://localhost/` (خلي شريط العنوان ظاهر) |
| `part2-moodle/docs/screenshots/04-moodle-dashboard.png` | Part 2 |

ظبّط الـ screenshots بحيث ماتظهرش فيها باسوردات.

---

## 8. التسليم

```bash
git add part1-cicd/docs/screenshots
git commit -m "Add screenshots"
git push
```

قبل ما تبعت اللينك:

- [ ] الـ repo Public ويفتح من متصفح تاني.
- [ ] `git ls-files | grep -E "^\.env$"` ما يرجّعش حاجة.
- [ ] مفيش باسوردات في الـ README أو الـ screenshots.
- [ ] الـ README فيه خطوات التشغيل (موجود).
- [ ] اللينك + الـ screenshots جاهزين، ولو الـ Moodle لسه، قول إنه جاي في commit تاني.

---

## 9. مشاكل شائعة

| المشكلة | الحل |
|---|---|
| `permission denied` على `docker.sock` | تأكد إن `user: root` موجود في خدمة jenkins وإنك عملت `up -d` بعد التعديل |
| `docker: command not found` جوه Jenkins | الـ image اتبنت من غير Docker CLI: `docker compose -f infra/docker-compose.yml build --no-cache jenkins` |
| `unauthorized` في `docker login` | الـ Realm مش متفعّل، أو الباسورد/اسم الـ credential غلط |
| `connection refused` على `:5000` | الـ HTTP connector على الـ repo مش متظبط، أو Nexus لسه بيقوم |
| `http: server gave HTTP response to HTTPS client` | العنوان مش `localhost`، ضيفه في `insecure-registries` |
| Jenkins مش لاقي الـ credential | الـ ID لازم يكون `nexus-docker-creds` بالظبط |
| Nginx بيرجّع 502 | التطبيق لسه ما اتعملوش deploy أو واقع: `docker logs demo-app` |
| `network devops-net not found` في Deploy | شغّل الـ infra الأول (`infra/docker-compose.yml`) عشان هو اللي بيعمل الشبكة |
| الـ Verify بيفشل بعد الـ Deploy | شوف `docker logs demo-app` و `docker inspect demo-app --format '{{.State.Health.Status}}'` |
| بورت 80 أو 8080 مشغول | وقّف الخدمة اللي ماسكاه (مثلاً `sudo systemctl stop apache2 nginx`) |

---

## 10. نقاط تشرحها في الـ interview

- **ليه `docker.sock`؟** عشان Jenkins يشغّل أوامر Docker على الـ daemon بتاع الـ host. ميزته بساطة، وعيبه صلاحيات عالية (أي حد يشغّل job يتحكم في الـ host)، وده كويس للـ lab بس.
- **ليه `localhost:5000`؟** الـ daemon على الـ host، وDocker بيعتبر registries على localhost insecure تلقائي، فمش محتاجين TLS.
- **ليه بنمسح الـ image المحلية قبل الـ Deploy؟** عشان نثبت إن النشر بيتم من Nexus مش من build محلي.
- **ليه `credentials()`؟** الأسرار بتتخزن في Jenkins مش في الـ repo، وبتتخبّى في اللوج.
- **ليه `resolver` في Nginx؟** عشان Nginx يقوم حتى لو التطبيق لسه ما اتعملوش deploy.
- **ليه شبكة `devops-net`؟** عشان Jenkins وNginx والتطبيق يتكلموا بالأسماء.
- **التحسينات الممكنة:** HTTPS على Nginx وNexus، GitHub webhook بدل Build Now، scan للـ image بـ Trivy، rollback للـ tag السابق، وJenkins agents بدل تشغيل الـ build على الـ controller.
