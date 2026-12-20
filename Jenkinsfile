pipeline {
    agent {
        kubernetes {
            yaml '''
apiVersion: v1
kind: Pod
spec:
  serviceAccountName: builder
  containers:
    - name: kaniko
      image: gcr.io/kaniko-project/executor:v1.23.2-debug
      command: ["/busybox/cat"]
      tty: true
      env:
        - {name: AWS_EC2_METADATA_DISABLED, value: "true"}
        - {name: AWS_SDK_LOAD_CONFIG, value: "true"}
      resources:
        requests: {cpu: 250m, memory: 512Mi}
    - name: git
      image: alpine/git:v2.47.2
      command: ["cat"]
      tty: true
      securityContext:
        runAsUser: 1000
'''
        }
    }
    options {
        disableConcurrentBuilds()
        skipDefaultCheckout()
        timeout(time: 30, unit: 'MINUTES')
    }
    triggers { pollSCM('H/5 * * * *') }
    stages {
        stage('Checkout') {
            steps {
                script {
                    def revision = checkout scm
                    env.IMAGE_TAG = revision.GIT_COMMIT.take(12) + '-' + env.BUILD_NUMBER
                }
            }
        }
        stage('Build and publish') {
            steps {
                container(name: 'kaniko', shell: '/busybox/sh') {
                    sh '''#!/busybox/sh
                        set -eu
                        /kaniko/executor --context="dir://$WORKSPACE/app" \
                          --dockerfile="$WORKSPACE/app/Dockerfile" \
                          --destination="${ECR_REPO:?}:$IMAGE_TAG"
                    '''
                }
            }
        }
        stage('Update GitOps') {
            steps {
                container('git') {
                    sh 'git clone --branch main --single-branch "$GITOPS_URL" gitops'
                    withCredentials([usernamePassword(credentialsId: 'gitops-write',
                        usernameVariable: 'GH_USER', passwordVariable: 'GH_TOKEN')]) {
                        sh 'sh ci/publish.sh'
                    }
                }
            }
        }
    }
}
