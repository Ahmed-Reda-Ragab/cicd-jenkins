# Task Manager Frontend

Static HTML, CSS, and JavaScript UI for the Task Manager API. It supports listing, creating, updating, and deleting tasks.

The UI sends API requests to the same-origin `/api` path. Nginx routes `/` to this frontend and `/api/` to the backend.

The independent frontend pipeline is defined in `Jenkinsfile`; its image is published to Nexus and deployed with `compose.yml`.
