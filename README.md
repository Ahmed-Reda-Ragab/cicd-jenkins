# DevOps Technical Assessment – Part 1: Environment & CI/CD

A local DevOps environment where **Jenkins** builds a Node.js (Express) application, pushes the Docker image to a **Nexus** registry, deploys it with **Docker Compose** by pulling the image back from Nexus, and exposes it through an **Nginx** reverse proxy.

## Architecture

```
                        ┌────────────────────────── Docker host (Ubuntu) ──────────────────────────┐
 Browser ── :80 ──────► │  nginx ──► demo-app:3000   (deployed from Nexus by the pipeline)          │
                        │                                                                           │
 Browser ── :8080 ────► │  jenkins ──(docker.sock)──► host Docker daemon ──► push/pull ──► nexus:5000│
 Browser ── :8081 ────► │  nexus  (UI :8081, Docker registry :5000)                                  │
                        └─────────────── all containers share the Docker network "devops-net" ──────┘
```

Pipeline flow: `GitHub → Jenkins → build + test → docker build → docker push (Nexus) → compose pull + up → curl via Nginx`

## Repository structure

```
.
├── Jenkinsfile                    # Declarative pipeline (6 stages)
├── app/                           # Sample Express application
│   ├── server.js                  #   routes: /, /health, /api/info
│   ├── package.json / package-lock.json
│   ├── test/app.test.js           #   unit tests (node:test)
│   ├── Dockerfile                 #   production image (node:20-alpine, non-root)
│   └── .dockerignore
├── deploy/
│   └── docker-compose.yml         # Application stack – image pulled from Nexus
├── infra/
│   ├── docker-compose.yml         # Jenkins + Nexus + Nginx
│   ├── jenkins/Dockerfile         # Jenkins LTS + Docker CLI + Compose + Node.js
│   └── nginx/conf.d/app.conf      # Reverse proxy config
├── scripts/
│   ├── setup-host.sh              # Installs Docker + Compose on Ubuntu
│   └── nexus-init.sh              # Optional: configures Nexus through its REST API
├── docs/
│   ├── GUIDE_AR.md                # Step-by-step guide (Arabic)
│   ├── SCRIPTS_LINE_BY_LINE_AR.md # Line-by-line script explanations (Arabic)
│   └── screenshots/               # Evidence screenshots
├── .env.example                   # Variable names only – no secrets
└── .gitignore
```

## Prerequisites

- Ubuntu 22.04/24.04 (VM or bare metal), 2+ CPU cores, 4 GB RAM or more, 20 GB free disk
- Ports free on the host: `80`, `8080`, `8081`, `5000`, `50000`
- A public GitHub repository containing this whole project (Jenkins checks the code out from it)
- All commands below are run from inside the `part1-cicd/` folder

## Quick start

```bash
# 1. Install Docker (skip if already installed), then re-login
sudo bash scripts/setup-host.sh

# 2. Start Jenkins, Nexus and Nginx
docker compose -f infra/docker-compose.yml up -d --build

# 3. Configure Nexus (UI steps in docs/GUIDE_AR.md, or use the script)
cp .env.example .env        # edit the two passwords, then:
set -a; source .env; set +a
bash scripts/nexus-init.sh

# 4. Jenkins: unlock, install suggested plugins, add the credential, create the pipeline job
docker exec jenkins cat /var/jenkins_home/secrets/initialAdminPassword
```

Jenkins one-time setup:

1. Open `http://localhost:8080`, paste the initial admin password, install the suggested plugins, create an admin user.
2. **Manage Jenkins → Credentials → Global → Add Credentials**: kind *Username with password*, username `jenkins-ci`, the password you set for Nexus, **ID `nexus-docker-creds`**.
3. **New Item → Pipeline** → *Pipeline script from SCM* → Git → your repository URL → branch `*/main` → script path `part1-cicd/Jenkinsfile` → Save → **Build Now**.

Then open `http://localhost/` – the application is served through Nginx.

## Pipeline stages

| # | Stage | What it does |
|---|-------|--------------|
| 1 | Checkout Source Code | `checkout scm` from GitHub |
| 2 | Build Application | `npm ci` and `npm test` in `app/` |
| 3 | Build Docker Image | Tags `localhost:5000/devops-demo-app:<BUILD_NUMBER>` and `:latest` |
| 4 | Push Docker Image to Nexus | `docker login` with Jenkins credentials, then `docker push` |
| 5 | Deploy Application | Removes the local tags, then `docker compose pull && up -d` so the image can only come from Nexus |
| 6 | Verify Deployment | Polls `http://nginx/health` (Jenkins → Nginx → app) and fails the build if it is not `UP` |

## Design notes

- **Docker-outside-of-Docker**: Jenkins mounts the host's `/var/run/docker.sock`; builds, pushes and deployments run on the host daemon. That is why the registry address is `localhost:5000` (a registry on `localhost` is treated as insecure/HTTP by Docker without extra configuration). For a non-localhost address, add it to `insecure-registries` in `/etc/docker/daemon.json`.
- **Shared network `devops-net`** is created by `infra/docker-compose.yml`; the app stack joins it as an external network so Nginx resolves `demo-app` by name.
- **Nginx starts before the first deployment**: the upstream is resolved at request time (`resolver 127.0.0.11` + variable in `proxy_pass`), so Nginx returns 502 until the app exists instead of crashing.
- **Image tags** use the build number for traceability; `latest` is also pushed.

## Security notes

- No credentials are stored in the repository. Nexus credentials live in Jenkins Credentials (`nexus-docker-creds`) and are used only through `credentials()` / `--password-stdin`. `.env` is git-ignored; `.env.example` holds placeholders only.
- Jenkins uses a dedicated Nexus user (`jenkins-ci`) limited to the `docker-hosted` repository.
- Lab trade-off: the Jenkins container runs as root to access the Docker socket. Anyone who can run Jenkins jobs can control the host Docker daemon, so do not expose this setup publicly.

## Using a different application

The pipeline is application-agnostic. To use another GitHub project, replace the contents of `app/` and adjust:

- the `Dockerfile` (build and start commands, exposed port),
- the `Build Application` stage in the `Jenkinsfile` (paths are relative to `PROJECT_DIR`) (e.g. `mvn package`, `pip install`),
- the port in `deploy/docker-compose.yml` and `infra/nginx/conf.d/app.conf`,
- the health-check path used by the `Verify Deployment` stage.

## Evidence (screenshots)

Stored in `docs/screenshots/`:

1. `01-jenkins-pipeline-success.png` – all stages green
2. `02-nexus-docker-image.png` – the image and tags in `docker-hosted`
3. `03-app-via-nginx.png` – application in the browser at `http://localhost/`

(The Moodle screenshot belongs to Part 2: see `../part2-moodle/`.)

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `permission denied ... docker.sock` in Jenkins | Make sure the Jenkins service has `user: root` and the socket is mounted (`docker compose -f infra/docker-compose.yml up -d`) |
| `unauthorized` on `docker login` | Enable the *Docker Bearer Token* realm in Nexus and re-check the credential ID/password |
| `connection refused` on `localhost:5000` | The Docker connector (HTTP, port 5000) is not set on the `docker-hosted` repository, or Nexus is still starting |
| Nginx `502 Bad Gateway` | The app is not deployed yet or failed its health check: `docker logs demo-app` |
| Nexus takes minutes to start | Normal on first run; watch `docker logs -f nexus` for "Started Sonatype Nexus" |
