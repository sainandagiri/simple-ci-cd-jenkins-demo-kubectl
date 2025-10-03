# Simple CI/CD Pipeline (Jenkins + Docker) — Ready in ~15 minutes

This repo contains a **minimal Spring Boot service** and a **Jenkins Declarative Pipeline** that:
1) checks out code,
2) builds & tests with **Maven inside Docker** (no local Maven required),
3) builds a Docker image,
4) optionally pushes to Docker Hub,
5) deploys locally by running the container and doing a health check.

## Prereqs
- **Docker Desktop** installed.
- **Jenkins** (you can run it in Docker; see below).
- (Optional) **Docker Hub** account if you want to push images.

## Run Jenkins in Docker (Mac/Linux)
```bash
docker network create jenkins-net || true

docker run -d --name jenkins   --restart unless-stopped   -p 8080:8080 -p 50000:50000   -v jenkins_home:/var/jenkins_home   -v /var/run/docker.sock:/var/run/docker.sock   --network jenkins-net   jenkins/jenkins:lts-jdk17
```

- Open Jenkins at http://localhost:8080 and follow the setup wizard.
- Install plugins: **Pipeline**, **Git**, **Credentials Binding**.
- Create a Credential (ID: `docker-hub`) with your Docker Hub username/password (optional).

## First run locally (no Jenkins)
```bash
./scripts/build_with_docker.sh
./scripts/run_local_docker.sh
# Now visit http://localhost:8080/hello
```

## Create a Jenkins Pipeline Job
- In Jenkins, create **"Pipeline"** type job.
- Set **"Pipeline from SCM"** with your Git repository URL (push this folder to GitHub).
- Environment variables (optional):
  - `DOCKERHUB_USER` = your Docker Hub username to enable push stage.
- Credentials:
  - If pushing, add credentials with ID `docker-hub` and pick it in the Jenkinsfile as already referenced.

## What you get
- Health endpoint: `GET /actuator/health`
- Demo endpoint: `GET /hello`

## Useful commands
```bash
# Build jar using Dockerized Maven
docker run --rm -v "$PWD":/app -w /app maven:3.9.6-eclipse-temurin-17 mvn -q clean package

# Build image, run container
docker build -t simple-ci-cd-demo:local .
docker run -d --name demo-app -p 8080:8080 simple-ci-cd-demo:local
curl -fsS http://localhost:8080/hello
```


## Deploying to Kubernetes with kubectl (this repo)

This repo now includes `k8s/` manifests and a Jenkinsfile that deploys using **kubectl**.

### Quick cluster (minikube) for local tests
```bash
# Install kubectl + minikube, then:
minikube start
kubectl get nodes
```

### Access for Jenkins
1. Get your kubeconfig (typically `~/.kube/config`) and add it to Jenkins as a **Secret file** credential with ID `kubeconfig-jenkins`.
2. Ensure your Jenkins agent has the `kubectl` binary. If you're running Jenkins in Docker, you can exec into it and install kubectl:
```bash
docker exec -u root -it jenkins bash -lc '
  curl -LO https://storage.googleapis.com/kubernetes-release/release/$(curl -s https://storage.googleapis.com/kubernetes-release/release/stable.txt)/bin/linux/amd64/kubectl
  install -m 0755 kubectl /usr/local/bin/kubectl
  kubectl version --client
'
```

### Image pull for private registries (optional)
```bash
kubectl -n staging create secret docker-registry regcred   --docker-server=index.docker.io   --docker-username=<user>   --docker-password=<password>   --docker-email=<email>

# Then add under spec.template.spec.imagePullSecrets in k8s/deployment.yaml:
# imagePullSecrets:
#   - name: regcred
```

### Manual one-time apply (dev check)
```bash
kubectl apply -f k8s/namespace-staging.yaml
kubectl -n staging apply -f k8s/service.yaml
sed "s|IMAGE_PLACEHOLDER|simple-ci-cd-demo:local|g" k8s/deployment.yaml | kubectl -n staging apply -f -
kubectl -n staging get all
kubectl -n staging port-forward deploy/demo-app 18080:8080
curl -fsS http://localhost:18080/hello
```
