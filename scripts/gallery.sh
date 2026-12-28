#!/bin/bash
# Checks every pack and writes gallery/.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh
scripts/build.sh --product fletch-tool
tool=$(swift build --show-bin-path 2>/dev/null)/fletch-tool
"$tool" check packs/*/ community/*/ > /dev/null
rm -f gallery/*.fletch gallery/index.json
"$tool" gallery gallery packs/*/ community/*/
