#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if command -v swift >/dev/null; then
  swift test
else
  docker run --rm --network none -v "$PWD:/src" -w /src swift:6.1-noble swift test
fi
