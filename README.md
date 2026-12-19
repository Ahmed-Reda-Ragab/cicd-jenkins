<div align="center">

# Task Manager Platform

### A containerized full-stack application with independent CI/CD pipelines

**FastAPI · Python · MySQL · Docker · Jenkins · Nexus · Nginx**

[Screenshots](#screenshots) · [Architecture](#architecture) · [CI/CD](#cicd-pipelines) · [Runbook](#deployment-runbook) · [اردو/العربية](./docs/GUIDE_AR.md)

</div>

---

## Project overview

Task Manager is a full-stack task management application packaged and deployed as three independently managed services: a **FastAPI backend**, a **static web frontend**, and a **MySQL database**.

The project demonstrates a practical delivery workflow: Jenkins tests and publishes versioned application images to Nexus, then deploys each component through its own pipeline. Nginx routes browser traffic to the frontend and API. Database setup is managed independently and uses the official MySQL image.

## Screenshots

### Jenkins pipeline overview

![Jenkins jobs for the Task Manager services](./docs/screenshots/00-jenkins-pipelines.png)

### Database pipeline

![MySQL database deployment pipeline](./docs/screenshots/01-database-pipeline.png)

### Backend pipeline

![FastAPI backend test and deployment pipeline](./docs/screenshots/02-backend-pipeline.png)

### Frontend pipeline

![Frontend deployment pipeline](./docs/screenshots/03-frontend-pipeline.png)

### Application

![Task Manager web application](./docs/screenshots/04-task-manager.png)

## Features

- Task API built with FastAPI and SQLAlchemy.
- Task Manager frontend served as a separate static web application.
- MySQL database with persistent storage and repeatable schema/seed setup.
- Independent Jenkins pipelines for the database, backend, and frontend.
- Automated backend tests before building and publishing its image.
- Versioned and `latest` application images stored in Nexus.
- Nginx reverse proxy for same-origin frontend and API access.
- Separate liveness (`/health/live`) and database-readiness (`/health`) checks.
- Optional Adminer database UI at `http://localhost:8088/`, bound to localhost.

## Architecture

```text
                         ┌────────────────────────────────┐
Browser ── HTTP :80 ───► │ Nginx                          │
                         │  /       ──► Frontend :8080    │
                         │  /api/*  ──► FastAPI :8000     │
                         └──────────────────┬─────────────┘
                                            │
                                            ▼
                                     MySQL :3306

Jenkins ──► Backend tests/build ──► Nexus ──► Backend deployment
        ├─► Frontend build ───────► Nexus ──► Frontend deployment
        └─► Database deployment ────────────► MySQL + schema
```

### Service endpoints

| Service | Address | Purpose |
|---|---|---|
| Frontend | [http://localhost/](http://localhost/) | Task Manager UI |
| API | [http://localhost:8000/](http://localhost:8000/) | FastAPI service, bound to loopback |
| API documentation | [http://localhost:8000/docs](http://localhost:8000/docs) | Swagger UI |
| API through Nginx | `http://localhost/api/` | Same-origin API routes |
| API liveness | `http://localhost:8000/health/live` | Confirms the API process is responsive |
| API readiness | `http://localhost:8000/health` | Confirms API and database connectivity |
| MySQL | `localhost:3306` | Database, bound to loopback |
| Adminer (optional) | [http://localhost:8088/](http://localhost:8088/) | Local database administration UI |
| Jenkins | [http://localhost:8080/](http://localhost:8080/) | CI/CD |
| Nexus | [http://localhost:8081/](http://localhost:8081/) | Docker registry UI; registry connector on port `5000` |

## CI/CD pipelines

Create one Jenkins Pipeline job per component. Each job uses **Pipeline script from SCM**, the project Git URL, and branch `master`:

| Job | Jenkinsfile | Pipeline responsibilities |
|---|---|---|
| `task-manager-database` | [`database/Jenkinsfile`](./database/Jenkinsfile) | Starts official MySQL and applies the schema and sample data |
| `task-manager-backend` | [`backend/Jenkinsfile`](./backend/Jenkinsfile) | Runs tests, builds and pushes the API image, deploys and verifies it |
| `task-manager-frontend` | [`frontend/Jenkinsfile`](./frontend/Jenkinsfile) | Builds and pushes the UI image, deploys and verifies it |

Run the database pipeline first, then the backend and frontend pipelines. Backend and frontend images are tagged with the Jenkins build number and `latest`, and published to Nexus. The database pipeline does **not** build a custom database image.

### Required Jenkins credentials

Create these entries under **Manage Jenkins → Credentials → Global**:

| Credential type | ID | Value |
|---|---|---|
| Username with password | `ci-user` | Nexus CI user `jenkins-ci` and its password |
| Secret text | `app-db-password` | Password for the MySQL application user |
| Secret text | `mysql-root-password` | MySQL root password |

Use stable, strong passwords for the database credentials. MySQL data is persisted; changing a Jenkins credential alone does not update a password in an existing database volume.

## Repository layout

```text
.
├── backend/
│   ├── app/                  # FastAPI application, API routes, database access
│   ├── tests/                # Backend tests
│   ├── alembic/              # Database migrations
│   ├── Dockerfile            # Python runtime and isolated test target
│   ├── compose.yml           # Backend service deployment
│   └── Jenkinsfile           # Backend CI/CD pipeline
├── database/
│   ├── compose.yml           # MySQL and optional Adminer
│   ├── init.sql              # Schema and sample records
│   └── Jenkinsfile           # Database deployment pipeline
├── frontend/
│   ├── index.html, app.js, style.css
│   ├── Dockerfile            # Static site image
│   ├── compose.yml           # Frontend service deployment
│   └── Jenkinsfile           # Frontend CI/CD pipeline
├── infra/
│   ├── docker-compose.yml    # Jenkins, Nexus, Nginx, shared network
│   └── nginx/conf.d/         # Reverse-proxy configuration
├── scripts/                  # Host setup and Nexus initialization
└── docs/
    ├── GUIDE_AR.md           # Arabic setup guide
    └── screenshots/          # Project and pipeline screenshots
```

## Deployment runbook

These are **server setup** steps; application images are built and deployed by Jenkins, not on a developer workstation.

### 1. Start CI infrastructure

On the Docker host, install Docker/Compose if needed, configure Nexus secrets in the ignored `.env` file using `.env.example`, then run:

```bash
docker compose -f infra/docker-compose.yml up -d --build
set -a
source .env
set +a
bash scripts/nexus-init.sh
```

The infrastructure stack creates the shared `devops-net` Docker network. Jenkins uses the host Docker socket to manage images and deployed containers.

### 2. Configure Jenkins

Create the three SCM Pipeline jobs listed above, using the corresponding Jenkinsfile path. Add the Jenkins credentials before starting the pipelines.

### 3. Deploy in order

1. Run `task-manager-database`.
2. Run `task-manager-backend`.
3. Run `task-manager-frontend`.
4. Open the frontend and API endpoints listed above.

For the initial installation, update the Nginx configuration on the Docker host from [`infra/nginx/conf.d/app.conf`](./infra/nginx/conf.d/app.conf) and reload Nginx after validating the configuration.

## Health checks and testing

- `GET /health/live` checks that the API process responds; it does not depend on MySQL.
- `GET /health` runs a lightweight database query and reports readiness.
- Backend unit tests run in the Dockerfile's dedicated `test` target and do not require a live database.
- The backend Jenkins pipeline performs the database-connected readiness check after deployment.

## Security considerations

- Keep `.env`, passwords, and other secrets out of Git. Jenkins credentials are used for CI/CD secrets.
- The API, MySQL, and Adminer host ports bind to `127.0.0.1`; expose them externally only behind suitable authentication and network controls.
- Jenkins has access to `/var/run/docker.sock`; Jenkins job permissions therefore effectively grant control of the Docker host. Restrict access to trusted users and do not expose this lab Jenkins instance publicly.
- Nexus uses an HTTP Docker connector for this lab setup. Use TLS and an appropriately secured registry for production.

## SRE improvement roadmap

The project is a foundation for exploring SRE practices. Useful next steps include:

1. Define service-level indicators such as API availability, request error rate, and latency percentiles.
2. Choose measurable SLOs and track an error budget over a representative observation period.
3. Add dashboards and actionable alerts for API health, latency, host resources, and database availability.
4. Automate database backups and regularly test restoration.
5. Add deployment health gates, release records, and rollback verification to the component pipelines.

## Documentation

- [Arabic setup and Jenkins guide](./docs/GUIDE_AR.md)
- [Frontend README](./frontend/README.md)
