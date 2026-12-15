#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

echo "==> 1. Installing CloudNativePG operator..."
kubectl apply --server-side -f https://raw.githubusercontent.com/cloudnative-pg/cloudnative-pg/release-1.31/releases/cnpg-1.31.0.yaml
kubectl rollout status deployment -n cnpg-system cnpg-controller-manager --timeout=180s

echo "==> 2. Installing cert-manager..."
kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.20.0/cert-manager.yaml
kubectl rollout status deployment -n cert-manager cert-manager-webhook --timeout=180s

echo "==> 3. Installing CNPG plugin-barman-cloud..."
until kubectl apply -f https://github.com/cloudnative-pg/plugin-barman-cloud/releases/download/v0.15.1/manifest.yaml; do
  sleep 5
done
kubectl rollout status deployment -n cnpg-system barman-cloud --timeout=180s

echo "==> 4. Deploying MinIO and ObjectStore..."
kubectl create secret generic minio-creds \
  --from-literal=ACCESS_KEY_ID=minioadmin \
  --from-literal=ACCESS_SECRET_KEY=minioadmin123 \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f "${SCRIPT_DIR}/minio.yaml"
kubectl wait --for=condition=complete job/minio-create-bucket --timeout=180s
kubectl apply -f "${SCRIPT_DIR}/objectstore.yaml"

echo "==> 5. Installing tasks-app Helm chart..."
helm upgrade --install tasks "${ROOT_DIR}/helm/tasks-app"

echo "==> Done! Check status with:"
echo "kubectl get pods,cluster,scheduledbackup,backup,svc"
