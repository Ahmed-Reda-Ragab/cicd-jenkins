// Declarative pipeline: Checkout -> Build -> Docker image -> Push to Nexus -> Deploy -> Verify
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '10'))
        timeout(time: 20, unit: 'MINUTES')
    }

    environment {
        // This pipeline lives in a sub-folder of the repository (Script Path: part1-cicd/Jenkinsfile).
        PROJECT_DIR = 'part1-cicd'

        // Nexus Docker registry. The Docker daemon runs on the host, so "localhost:5000" is the
        // Nexus HTTP connector published on the host (Docker treats localhost registries as insecure by default).
        REGISTRY   = 'localhost:5000'
        IMAGE_NAME = 'devops-demo-app'
        IMAGE_TAG  = "${env.BUILD_NUMBER}"
        IMAGE      = "${REGISTRY}/${IMAGE_NAME}:${IMAGE_TAG}"
        IMAGE_LATEST = "${REGISTRY}/${IMAGE_NAME}:latest"

        // Jenkins credential (Username with password) -> exposes NEXUS_CREDS_USR / NEXUS_CREDS_PSW.
        // Create it in the Jenkins UI with ID "nexus-docker-creds". Nothing secret lives in this repo.
        NEXUS_CREDS = credentials('nexus-docker-creds')
    }

    stages {
        stage('Checkout Source Code') {
            steps {
                checkout scm
            }
        }

        stage('Build Application') {
            steps {
                dir("${env.PROJECT_DIR}/app") {
                    sh 'node --version && npm --version'
                    sh 'npm ci'
                    sh 'npm test'
                }
            }
        }

        stage('Build Docker Image') {
            steps {
                sh '''
                    docker build -t "$IMAGE" -t "$IMAGE_LATEST" "$PROJECT_DIR/app"
                '''
            }
        }

        stage('Push Docker Image to Nexus') {
            steps {
                sh '''
                    echo "$NEXUS_CREDS_PSW" | docker login "$REGISTRY" -u "$NEXUS_CREDS_USR" --password-stdin
                    docker push "$IMAGE"
                    docker push "$IMAGE_LATEST"
                '''
            }
            post {
                always {
                    sh 'docker logout "$REGISTRY" || true'
                }
            }
        }

        stage('Deploy Application') {
            steps {
                // Remove the locally built tags so the deployment can only succeed by pulling from Nexus.
                sh '''
                    PREVIOUS_IMAGE_FILE="$WORKSPACE/.previous-image.txt"
                    export APP_IMAGE="$IMAGE"
                    if PREVIOUS_IMAGE="$(docker inspect --format '{{.Config.Image}}' demo-app 2>/dev/null)"; then
                        echo "$PREVIOUS_IMAGE" > "$PREVIOUS_IMAGE_FILE"
                        echo "Previous image: $PREVIOUS_IMAGE"
                    else
                        rm -f "$PREVIOUS_IMAGE_FILE"
                        echo "No previous application deployment found"
                    fi

                    docker rmi "$IMAGE" "$IMAGE_LATEST" || true

                    rollback() {
                        if [[ -s "$PREVIOUS_IMAGE_FILE" ]]; then
                            PREVIOUS_IMAGE="$(cat "$PREVIOUS_IMAGE_FILE")"
                            echo "Rolling back to $PREVIOUS_IMAGE"
                            export APP_IMAGE="$PREVIOUS_IMAGE"
                            docker compose -f "$PROJECT_DIR/deploy/docker-compose.yml" pull
                            docker compose -f "$PROJECT_DIR/deploy/docker-compose.yml" up -d --remove-orphans
                        else
                            echo "Rollback skipped: no previous application image" >&2
                        fi
                    }

                    echo "$NEXUS_CREDS_PSW" | docker login "$REGISTRY" -u "$NEXUS_CREDS_USR" --password-stdin
                    if ! docker compose -f "$PROJECT_DIR/deploy/docker-compose.yml" pull; then
                        rollback
                        docker logout "$REGISTRY" || true
                        exit 1
                    fi
                    if ! docker compose -f "$PROJECT_DIR/deploy/docker-compose.yml" up -d --remove-orphans; then
                        rollback
                        docker logout "$REGISTRY" || true
                        exit 1
                    fi
                    docker logout "$REGISTRY" || true
                '''
            }
        }

        stage('Verify Deployment') {
            steps {
                // Jenkins and Nginx share the "devops-net" network, so we test the full path:
                // Jenkins -> Nginx -> demo-app.
                sh '''
                    for i in $(seq 1 15); do
                        if curl -fsS http://nginx/health | tee /dev/stderr | grep -q '"status":"UP"'; then
                            echo
                            echo "Deployment verified on attempt $i"
                            exit 0
                        fi
                        echo "Waiting for the app... ($i/15)"
                        sleep 4
                    done
                    echo "Verification FAILED" >&2
                    docker logs --tail 50 demo-app || true

                    PREVIOUS_IMAGE_FILE="$WORKSPACE/.previous-image.txt"
                    if [[ -s "$PREVIOUS_IMAGE_FILE" ]]; then
                        PREVIOUS_IMAGE="$(cat "$PREVIOUS_IMAGE_FILE")"
                        echo "Rolling back to $PREVIOUS_IMAGE"
                        export APP_IMAGE="$PREVIOUS_IMAGE"
                        echo "$NEXUS_CREDS_PSW" | docker login "$REGISTRY" -u "$NEXUS_CREDS_USR" --password-stdin
                        docker compose -f "$PROJECT_DIR/deploy/docker-compose.yml" pull
                        docker compose -f "$PROJECT_DIR/deploy/docker-compose.yml" up -d --remove-orphans
                        docker logout "$REGISTRY" || true

                        for i in $(seq 1 10); do
                            if curl -fsS http://nginx/health | grep -q '"status":"UP"'; then
                                echo "Rollback completed and health check passed"
                                exit 1
                            fi
                            sleep 3
                        done
                        echo "Rollback deployment is not healthy" >&2
                    else
                        echo "Rollback skipped: no previous application image" >&2
                    fi
                    exit 1
                '''
            }
        }
    }

    post {
        success {
            echo "Build #${env.BUILD_NUMBER} deployed. Open http://localhost/ to see it."
        }
        failure {
            echo 'Pipeline failed. Check the stage logs above.'
        }
    }
}
