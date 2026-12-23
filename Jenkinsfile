pipeline {
  agent {
    label 'trusted-docker'
  }

  options {
    skipDefaultCheckout()
    disableConcurrentBuilds()
    timeout(time: 45, unit: 'MINUTES')
    timestamps()
  }

  triggers {
    pollSCM('H/10 * * * *')
  }

  environment {
    APP        = 'pomodoro'
    APP_HOST   = 'pomodoro.zyzmo-server.com'
    REGISTRY   = 'localhost:5000'
    NOMAD_ADDR = 'http://127.0.0.1:4646'
  }

  stages {
    stage('Checkout') {
      steps {
        checkout scm

        script {
          def shortCommit = sh(
            script: 'git rev-parse --short=12 HEAD',
            returnStdout: true
          ).trim()
          env.IMAGE = "${env.REGISTRY}/${env.APP}:${shortCommit}"
        }
      }
    }

    stage('Test') {
      steps {
        sh 'docker build --target test -t "$APP:test-$BUILD_NUMBER" .'
      }
    }

    stage('Package') {
      steps {
        sh 'docker build -t "$IMAGE" .'
      }
    }

    stage('Scan') {
      steps {
        sh '''
          docker run --rm \
            -v /var/run/docker.sock:/var/run/docker.sock \
            -v devplatform_trivy:/root/.cache/trivy \
            ghcr.io/aquasecurity/trivy:0.69.3 \
            image \
            --severity HIGH,CRITICAL \
            --exit-code 1 \
            "$IMAGE"
        '''
      }
    }

    stage('Publish') {
      when {
        branch 'main'
      }

      steps {
        withCredentials([
          usernamePassword(
            credentialsId: 'registry-ci',
            usernameVariable: 'REG_USER',
            passwordVariable: 'REG_PASSWORD'
          )
        ]) {
          sh '''
            set +x

            DOCKER_CONFIG=$(mktemp -d) || exit 1
            export DOCKER_CONFIG

            trap 'rm -rf "$DOCKER_CONFIG"' EXIT

            printf '%s' "$REG_PASSWORD" |
              docker login "$REGISTRY" \
                -u "$REG_USER" \
                --password-stdin

            docker push "$IMAGE"
          '''
        }
      }
    }

    stage('Deploy') {
      when {
        branch 'main'
      }

      steps {
        withCredentials([
          string(
            credentialsId: 'nomad-deploy',
            variable: 'NOMAD_TOKEN'
          )
        ]) {
          sh '''
            set +x

            nomad job plan \
              -var "image=$IMAGE" \
              -var "hostname=$APP_HOST" \
              deploy.nomad.hcl || test "$?" = 1

            nomad job run \
              -var "image=$IMAGE" \
              -var "hostname=$APP_HOST" \
              deploy.nomad.hcl
          '''
        }
      }
    }

    stage('Verify route') {
      when {
        branch 'main'
      }

      steps {
        sh '''
          for attempt in 1 2 3 4 5 6 7 8 9 10; do

            if code=$(curl --noproxy '*' \
              -sS --max-time 4 \
              -o /dev/null \
              -w '%{http_code}' \
              -H "Host: $APP_HOST" \
              http://127.0.0.1:18080/); then

              case "$code" in
                2??)
                  echo "$APP_HOST returned HTTP $code"
                  exit 0
                  ;;
              esac
            fi

            sleep 3
          done

          echo "Route failed for $APP_HOST (HTTP $code)." >&2
          exit 1
        '''
      }
    }
  }

  post {
    always {
      sh '''
        docker image rm "$APP:test-$BUILD_NUMBER" \
          >/dev/null 2>&1 || true
      '''
    }
  }
}
