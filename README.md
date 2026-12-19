# Task Manager CI/CD

This repository contains three separately deployed projects: a FastAPI backend, a static frontend, and a MySQL database. Each has its own Jenkinsfile and Compose definition. The backend and frontend images are pushed to Nexus; the database uses the official MySQL image. Nginx serves the frontend and proxies API requests.

## Service URLs

- Frontend: `http://localhost/`
- API: `http://localhost:8000/`
- API docs: `http://localhost:8000/docs`
- MySQL: `localhost:3306`
- Jenkins: `http://localhost:8080`
- Nexus: `http://localhost:8081` (registry: `localhost:5000`)

## Repository layout

```text
.
├── backend/
│   ├── Jenkinsfile              # Test, build, push, deploy, verify API
│   ├── compose.yml              # API service
│   ├── Dockerfile               # Python 3.12 API and test targets
│   └── app/, tests/, alembic/   # API source, tests, and migrations
├── frontend/
│   ├── Jenkinsfile              # Build, push, deploy, verify UI
│   ├── compose.yml              # Frontend service
│   └── Dockerfile               # Static UI image
├── database/
│   ├── Jenkinsfile              # Deploy official MySQL and apply schema
│   ├── compose.yml              # MySQL service and persistent volume
│   └── init.sql                 # Schema and idempotent sample data
├── infra/
│   ├── docker-compose.yml       # Jenkins, Nexus, Nginx, shared network
│   └── nginx/conf.d/app.conf    # Routes UI and API
└── scripts/                     # Host setup and Nexus initialization
```

## Jenkins pipelines

Create three separate Jenkins Pipeline jobs. Each uses **Pipeline script from SCM**, the same Git repository (`https://github.com/Ahmed-Reda-Ragab/cicd-jenkins.git`) and branch `*/master`, but a different Script Path. Disable the old job that used the root-level `Jenkinsfile`.

| Job | Script Path | Purpose |
|---|---|---|
| `task-manager-database` | `database/Jenkinsfile` | Start MySQL and apply the schema/sample data |
| `task-manager-backend` | `backend/Jenkinsfile` | Run backend tests, publish the API image, deploy and verify it |
| `task-manager-frontend` | `frontend/Jenkinsfile` | Publish and deploy the frontend image, then verify it through Nginx |

Run the database job first, then the backend and frontend jobs. The database job uses the official `mysql:8.0` image; it does not build or push a custom database image. `database/init.sql` is sent to MySQL by that job and is safe to apply more than once.

### Jenkins credentials

Add these credentials under **Manage Jenkins → Credentials → Global**:

| Kind | ID | Value |
|---|---|---|
| Username with password | `ci-user` | Nexus user `jenkins-ci` and its password |
| Secret text | `app-db-password` | Stable MySQL application-user password |
| Secret text | `mysql-root-password` | Stable MySQL root password |

Keep the two database credentials stable. The MySQL data volume persists across pipeline runs, and changing a Jenkins credential alone does not change the password already stored in MySQL.
Use random hex-only passwords (for example, generate them with `openssl rand -hex 24`) because the backend builds its MySQL connection URL from the credential.

## Infrastructure setup

Use Ubuntu 22.04/24.04 with Docker and Docker Compose. Ports `80`, `8080`, `8081`, `3306`, `5000`, `50000`, and `8000` must be available.

```bash
sudo bash scripts/setup-host.sh
cp .env.example .env
```

Set `NEXUS_NEW_ADMIN_PASSWORD` and `NEXUS_CI_PASSWORD` in the ignored `.env` file, then start the CI infrastructure and configure Nexus:

```bash
docker compose -f infra/docker-compose.yml up -d --build
set -a; source .env; set +a
bash scripts/nexus-init.sh
```

The infrastructure Compose project creates the shared `devops-net` network used by all three services. Jenkins mounts the host Docker socket, so Jenkins jobs build/pull and deploy through the host Docker daemon.
If the infrastructure is already running with the previous Nginx config, update the infra checkout on that Docker host and reload Nginx with `docker exec nginx nginx -s reload` before running the component jobs.

## Request routing

- `http://localhost/` is proxied to the frontend.
- `/api/`, `/health`, `/docs`, and `/openapi.json` are proxied to the backend.
- The backend is also published on `127.0.0.1:8000`; MySQL is published on `127.0.0.1:3306`.

The frontend and backend pipelines publish build-number and `latest` tags to the Nexus `docker-hosted` repository. The frontend calls the API through the same-origin `/api` route.

### Database checks

The backend build and unit tests do not connect to MySQL. Test settings use dummy values and the DB password is only bound to deployment/recovery stages. At runtime, `/health/live` checks only that the API process responds; `/health` is a readiness check that runs `SELECT 1` against MySQL. Jenkins calls `/health` after deployment, so that database access is intentional.

## Security notes

- Do not commit `.env` or database passwords. Jenkins secrets are supplied via Credentials.
- The API and database host ports bind to loopback; the frontend is reached through Nginx on port 80.
- Anyone who can run Jenkins jobs can control the Docker host through its mounted socket. Keep this lab private and access-controlled.

## Troubleshooting

| Symptom | Check |
|---|---|
| `permission denied ... docker.sock` | Jenkins must run as root with `/var/run/docker.sock` mounted |
| `unauthorized` during image push/pull | Verify Nexus Docker Bearer Token Realm and the `ci-user` credential |
| `network devops-net not found` | Start `infra/docker-compose.yml` before the component pipelines |
| Backend health check fails | Run the database pipeline first; check `task-manager-db` and `task-manager-api` logs |
| Nginx returns 502 | Check that the backend and frontend jobs completed and the containers are healthy |
| Database password errors | Keep the Jenkins credentials consistent with the existing MySQL volume |
