#!/usr/bin/env bash
# One-time setup in a new disposable k3d cluster with preloaded images.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${KUBECONFIG:?Provide the isolated k3d kubeconfig}"
context=$(kubectl config current-context)
[[ $context == k3d-neo-hpa-* ]]
[[ $(kubectl config view --minify -o jsonpath='{.clusters[0].cluster.server}') == https://127.0.0.1:* ]]
kubectl create namespace django
kube() { kubectl --context "$context" -n django "$@"; }
password=$(openssl rand -hex 24)
printf 'DB_PASSWORD=%s\nDB_HOST=postgres\n' "$password" | kube create secret generic django-db --from-env-file=/dev/stdin
printf 'POSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 24)" | kube create secret generic pg-admin --from-env-file=/dev/stdin
kube create configmap init-sql --from-file=Django/init.sql
kube create -f - <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: postgres
  labels: {app: postgres}
spec:
  automountServiceAccountToken: false
  volumes:
    - name: init
      configMap: {name: init-sql}
  containers:
    - name: db
      image: postgres:16-alpine
      ports: [{containerPort: 5432}]
      volumeMounts:
        - name: init
          mountPath: /docker-entrypoint-initdb.d
      envFrom:
        - secretRef: {name: pg-admin}
        - secretRef: {name: django-db}
      env:
        - {name: POSTGRES_DB, value: django}
      readinessProbe:
        exec: {command: [pg_isready, -h, 127.0.0.1, -U, postgres, -d, django]}
        periodSeconds: 2
YAML
kube expose pod postgres --port=5432
kube wait --for=condition=Ready pod/postgres --timeout=150s
# Only the disposable PostgreSQL instance runs without TLS.
for template in migrate configmap service deployment hpa; do
  helm template django charts/django-app -n django --show-only "templates/$template.yaml" \
    --set image.repository=neoversity-final-django,image.tag=local |
    sed 's/value: require$/value: disable/' | kube create -f -
  if [[ $template == migrate ]]; then
    kube wait --for=condition=complete job/django-migrate --timeout=150s
  fi
done
kube rollout status deployment/django --timeout=180s
