#!/usr/bin/env bash
set -euo pipefail
rollout="${1:?usage: $0 <bluegreen-demo|canary-demo>}"
kubectl argo rollouts abort "$rollout" -n rollout-demo

