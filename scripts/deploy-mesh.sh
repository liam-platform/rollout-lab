#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version=1.32.1

helm repo add istio https://blob.istio.io/istio-release/charts
helm upgrade --install istio-base istio/base --version "$version" \
  --kube-context orbstack -n istio-system --create-namespace --wait
helm upgrade --install istiod istio/istiod --version "$version" \
  --kube-context orbstack -n istio-system --wait

# Create the initial configuration once. Argo owns live selectors and route weights.
if ! kubectl --context orbstack -n rollout-demo get rollout mesh-canary >/dev/null 2>&1; then
  kubectl --context orbstack -n rollout-demo apply -f "$ROOT/k8s/mesh-canary.yaml"
fi
kubectl --context orbstack -n rollout-demo rollout status deploy/mesh-canary-traffic --timeout=180s
kubectl --context orbstack -n rollout-demo wait --for=condition=Available rollout/mesh-canary --timeout=180s
