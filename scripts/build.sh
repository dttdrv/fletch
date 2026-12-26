#!/bin/bash
# Builds everything and prints only what needs attention.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh
swift build "$@" 2>&1 | sed $'s/\x1b\\[[0-9;]*m//g' | grep -vE '^error: SwiftCompile|search path .* not found' \
  | grep -E '(error|warning):|Build complete|Build failed' | sort -u
