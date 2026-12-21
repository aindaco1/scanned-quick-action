#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

if [ "$#" -eq 0 ]; then set -- --verify; fi
python3 shared/dust-wave-platform/tools/macos-quick-action/quick_action.py "$@"
if [ "$1" = --verify ]; then
    python3 -B -m unittest discover -s tests
fi
