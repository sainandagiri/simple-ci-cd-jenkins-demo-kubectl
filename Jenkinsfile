pipeline {
  agent any

  environment {
    APP_NAME = 'demo-app'
    IMAGE_REPO = "${DOCKERHUB_USER ?: 'local'}/simple-ci-cd-demo"
    IMAGE_TAG  = "${env.BUILD_NUMBER}-${env.GIT_COMMIT?.take(7)}"
    IMAGE_URI  = "${IMAGE_REPO}:${IMAGE_TAG}"
    NAMESPACE_STG = "staging"
    NAMESPACE_PROD = "prod"
    // Add a Jenkins "Secret file" credential with ID 'kubeconfig-jenkins' (the ~/.kube/config content)
    KUBECONFIG = credentials('kubeconfig-jenkins')
  }

  options { timestamps(); ansiColor('xterm'); }

  parameters {
    booleanParam(name: 'PROMOTE_TO_PROD', defaultValue: false, description: 'Deploy to prod after staging?')
  }

  stages {
    stage('Checkout') {
      steps { checkout scm }
    }

    stage('Build & Unit Test (Dockerized Maven)') {
      steps {
        sh '''
          docker run --rm -v "$PWD":/app -w /app maven:3.9.6-eclipse-temurin-17 mvn -q clean test
          docker run --rm -v "$PWD":/app -w /app maven:3.9.6-eclipse-temurin-17 mvn -q -DskipTests package
        '''
        junit '**/target/surefire-reports/*.xml'
        archiveArtifacts artifacts: 'target/*.jar', fingerprint: true
      }
    }

    stage('Docker Build') {
      steps {
        sh 'docker build -t "${IMAGE_URI}" .'
      }
    }

    stage('Docker Push (optional if DOCKERHUB_USER set)') {
      when { expression { return env.DOCKERHUB_USER?.trim() } }
      steps {
        withCredentials([usernamePassword(credentialsId: 'docker-hub', usernameVariable: 'USR', passwordVariable: 'PSW')]) {
          sh '''
            echo "$PSW" | docker login -u "$USR" --password-stdin
            docker push "${IMAGE_URI}"
          '''
        }
      }
    }

    stage('Kubernetes Deploy: Staging') {
      steps {
        sh '''
          export KUBECONFIG="${KUBECONFIG}"

          # Ensure namespaces exist
          kubectl get ns "${NAMESPACE_STG}" >/dev/null 2>&1 || kubectl create ns "${NAMESPACE_STG}"
          kubectl get ns "${NAMESPACE_PROD}" >/dev/null 2>&1 || kubectl create ns "${NAMESPACE_PROD}"

          # Apply base resources (namespace, service, deployment) into staging
          kubectl -n "${NAMESPACE_STG}" apply -f k8s/service.yaml
          # Replace image placeholder on first apply (or you can keep a dummy then set image)
          sed "s|IMAGE_PLACEHOLDER|${IMAGE_URI}|g" k8s/deployment.yaml | kubectl -n "${NAMESPACE_STG}" apply -f -

          # Rollout + wait
          kubectl -n "${NAMESPACE_STG}" rollout status deploy/${APP_NAME} --timeout=120s

          # Basic smoke: port-forward and curl
          POD=$(kubectl -n "${NAMESPACE_STG}" get pod -l app=${APP_NAME} -o jsonpath='{.items[0].metadata.name}')
          kubectl -n "${NAMESPACE_STG}" port-forward "$POD" 18080:8080 >/tmp/pf.log 2>&1 &
          PF_PID=$!
          sleep 4
          curl -fsS http://localhost:18080/actuator/health
          kill $PF_PID || true
        '''
      }
    }

    stage('Manual Approval for Prod') {
      when { expression { return params.PROMOTE_TO_PROD } }
      steps {
        timeout(time: 10, unit: 'MINUTES') {
          input message: "Promote ${APP_NAME} ${IMAGE_URI} to PROD?"
        }
      }
    }

    stage('Kubernetes Deploy: Prod (kubectl)') {
      when { expression { return params.PROMOTE_TO_PROD } }
      steps {
        sh '''
          export KUBECONFIG="${KUBECONFIG}"
          kubectl -n "${NAMESPACE_PROD}" apply -f k8s/service.yaml
          sed "s|IMAGE_PLACEHOLDER|${IMAGE_URI}|g" k8s/deployment.yaml | kubectl -n "${NAMESPACE_PROD}" apply -f -
          kubectl -n "${NAMESPACE_PROD}" rollout status deploy/${APP_NAME} --timeout=180s
        '''
      }
    }
  }

  post {
    success {
      echo "✅ Staging deployed to namespace '${NAMESPACE_STG}'. Optional prod deploy done: ${params.PROMOTE_TO_PROD}"
    }
    always {
      cleanWs(deleteDirs: true, notFailBuild: true)
    }
  }
}
