#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

docker build -t rollout-demo:v1 "$ROOT/app"

helm upgrade --install argo-rollouts argo/argo-rollouts \
  --namespace argo-rollouts --create-namespace --version 2.43.12 --wait

kubectl apply -f "$ROOT/k8s/namespace.yaml"
kubectl create namespace observability --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -f "$ROOT/observability/dashboard.yaml"

helm upgrade --install prometheus prometheus-community/prometheus \
  --namespace observability --version 31.0.2 \
  -f "$ROOT/observability/prometheus-values.yaml" --wait
helm upgrade --install grafana grafana/grafana \
  --namespace observability --version 10.5.15 \
  -f "$ROOT/observability/grafana-values.yaml" --wait

kubectl apply -f "$ROOT/k8s/bluegreen.yaml"
kubectl apply -f "$ROOT/k8s/canary.yaml"
kubectl wait --for=condition=available deployment --all -n rollout-demo --timeout=180s
kubectl wait --for=condition=Available rollout --all -n rollout-demo --timeout=180s

echo "Lab deployed. Run: ./scripts/open-dashboard.sh"

