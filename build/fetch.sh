#!/usr/bin/env bash
# Fetches Dawn at the commit in versions, with the third-party code it builds from, into dawn/.
set -euo pipefail
cd "$(dirname "$0")/.."
source ./versions

if [ ! -d dawn/.git ]; then
    git init -q dawn
    git -C dawn remote add origin https://dawn.googlesource.com/dawn
fi
git -C dawn fetch -q --depth 1 --no-recurse-submodules origin "$DAWN_COMMIT"
git -C dawn -c advice.detachedHead=false checkout -q FETCH_HEAD
"$(command -v python3 || command -v python)" dawn/tools/fetch_dawn_dependencies.py --directory dawn
