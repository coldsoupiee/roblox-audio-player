#!/bin/sh
# Needs lune (https://github.com/lune-org/lune). Usage: tests/run.sh [output.f32]
set -e
cd "$(dirname "$0")/.."
mkdir -p .cache
for f in music/VibeAce/*.txt; do base64 -d "$f" > ".cache/$(basename "$f" .txt).bin"; done
cp src/shared/Adpcm.luau tests/simtask.luau .cache/
# "task" runs on a simulated clock in the test
sed '0,/^local Adpcm/s//local task = require(".\/simtask")\nlocal Adpcm/' src/shared/StreamPlayer.luau > .cache/StreamPlayer.luau
"${LUNE:-lune}" run tests/stream "$@"
