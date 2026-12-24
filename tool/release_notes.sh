#!/bin/bash
# Prints what CHANGELOG.md says about a version.
# Usage: tool/release_notes.sh 1.0.0
set -euo pipefail
cd "$(dirname "$0")/.."

notes=$(awk -v heading="## [$1]" '
  /^## / { inside = index($0, heading) == 1; next }
  inside
' CHANGELOG.md)
if [ -z "$notes" ]; then
  echo "CHANGELOG.md says nothing about version $1." >&2
  exit 1
fi
echo "$notes"
