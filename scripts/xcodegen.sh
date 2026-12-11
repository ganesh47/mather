#!/usr/bin/env bash
set -euo pipefail
# Keep generated files identical locally, in CI and in security-analysis builds.
task_dir=$(mktemp -d)
trap 'rm -rf "$task_dir"' EXIT
curl --fail --silent --show-error --location --proto '=https' --tlsv1.2 \
  https://github.com/yonaskolb/XcodeGen/releases/download/2.49.0/xcodegen.zip \
  --output "$task_dir/xcodegen.zip"
echo "ae5598b33a19ad1e23e775d6648f97375c3529c970905f489358a21055b65e53  $task_dir/xcodegen.zip" \
  | shasum -a 256 --check --status
ditto -x -k "$task_dir/xcodegen.zip" "$task_dir/tool"
"$task_dir/tool/xcodegen/bin/xcodegen" "$@"
