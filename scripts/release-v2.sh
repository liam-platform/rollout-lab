#!/usr/bin/env bash
set -euo pipefail

if [[ $# -eq 0 ]]; then
  set -- bluegreen-demo canary-demo
fi
for rollout in "$@"; do
  kubectl --context orbstack -n rollout-demo patch rollout "$rollout" --type json -p='[
    {"op":"replace","path":"/spec/template/spec/containers/0/env/0/value","value":"v2"},
    {"op":"replace","path":"/spec/template/spec/containers/0/env/1/value","value":"green"}
  ]'
done

echo "Requested v2 for: $*"

