#!/usr/bin/env bash
set -euo pipefail
IMAGE=simple-ci-cd-demo:local
docker build -t $IMAGE .
docker rm -f demo-app || true
docker run -d --name demo-app -p 8080:8080 $IMAGE
echo "App running at http://localhost:8080/hello"
