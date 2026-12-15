#!/usr/bin/env bash

kubectl apply --server-side -f https://raw.githubusercontent.com/cloudnative-pg/cloudnative-pg/release-1.31/releases/cnpg-1.31.0.yaml
kubectl rollout status deployment -n cnpg-system cnpg-controller-manager --timeout=180s

kubectl apply -f https://github.com/cert-manager/cert-manager/releases/download/v1.20.0/cert-manager.yaml
kubectl rollout status deployment -n cert-manager cert-manager-webhook --timeout=180s

until kubectl apply -f https://github.com/cloudnative-pg/plugin-barman-cloud/releases/download/v0.15.1/manifest.yaml; do
  sleep 5
done
kubectl rollout status deployment -n cnpg-system barman-cloud --timeout=180s

kubectl create secret generic minio-creds \
  --from-literal=ACCESS_KEY_ID=minioadmin \
  --from-literal=ACCESS_SECRET_KEY=minioadmin123

kubectl apply -f k8s/minio.yaml
kubectl wait --for=condition=complete job/minio-create-bucket --timeout=180s
kubectl apply -f k8s/barmanobjectstore.yaml

helm upgrade --install tasks ./helm/tasks-app
