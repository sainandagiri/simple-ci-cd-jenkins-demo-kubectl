#!/usr/bin/env bash
set -euo pipefail
docker run --rm -v "$PWD":/app -w /app maven:3.9.6-eclipse-temurin-17 mvn -q clean package
