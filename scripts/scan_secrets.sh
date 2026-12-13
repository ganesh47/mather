#!/usr/bin/env bash
set -euo pipefail
task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
scanner=$(command -v gitleaks || true)
if [[ -z "$scanner" ]] || [[ "$($scanner version)" != "8.30.1" ]]; then
  [[ "$(uname -s)-$(uname -m)" == "Linux-x86_64" ]] || {
    echo 'Install gitleaks 8.30.1 to run the history scan on this platform.' >&2
    exit 1
  }
  curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 \
    https://github.com/gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_linux_x64.tar.gz \
    --output "$task_dir/gitleaks.tar.gz"
  echo "551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb  $task_dir/gitleaks.tar.gz" | sha256sum --check --status
  tar -xzf "$task_dir/gitleaks.tar.gz" -C "$task_dir" gitleaks
  scanner="$task_dir/gitleaks"
fi
"$scanner" git --redact=100 --no-banner --log-opts=--all
