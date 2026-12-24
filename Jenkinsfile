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
    TEST_IMAGE = "${APP}:test-${BUILD_NUMBER}"
    APP_HOST   = 'pomodoro.zyzmo-server.com'
    REGISTRY   = 'localhost:5000'
    NOMAD_ADDR = 'http://127.0.0.1:4646'
  }

  stages {
    stage('Checkout') {
      steps {
        script {
          def revision = checkout scm
          def branchName = env.BRANCH_NAME ?: revision.GIT_BRANCH?.replaceFirst('^origin/', '')
          env.RELEASE_BUILD = (branchName == 'master' && !env.CHANGE_ID && !env.TAG_NAME).toString()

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
        script {
          docker.build(env.TEST_IMAGE, '--target test .')
        }
      }
    }

    stage('Package') {
      steps {
        script {
          docker.build(env.IMAGE)
        }
      }
    }

    stage('Scan') {
      steps {
        script {
          docker.image('ghcr.io/aquasecurity/trivy:0.69.3').inside(
            '--entrypoint= --user 0:0 ' +
            '-v /var/run/docker.sock:/var/run/docker.sock ' +
            '-v devplatform_trivy:/root/.cache/trivy'
          ) {
            sh 'trivy image --severity HIGH,CRITICAL --exit-code 1 "$IMAGE"'
          }
        }
      }
    }

    stage('Publish') {
      when {
        environment name: 'RELEASE_BUILD', value: 'true'
      }

      steps {
        script {
          docker.withRegistry("https://${env.REGISTRY}", 'registry-ci') {
            docker.image(env.IMAGE).push()
          }
        }
      }
    }

    stage('Deploy') {
      when {
        environment name: 'RELEASE_BUILD', value: 'true'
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
        environment name: 'RELEASE_BUILD', value: 'true'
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
      script {
        catchError(buildResult: 'SUCCESS', catchInterruptions: false, message: 'Test image cleanup failed') {
          def testImage = docker.image(env.TEST_IMAGE)
          if (testImage.exists()) {
            testImage.remove()
          }
        }
      }
    }
  }
}
