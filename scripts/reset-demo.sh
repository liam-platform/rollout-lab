#!/usr/bin/env bash
set -euo pipefail
kubectl delete namespace rollout-demo observability argo-rollouts --ignore-not-found --wait

