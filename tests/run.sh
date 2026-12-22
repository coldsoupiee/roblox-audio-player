#!/bin/sh
# Needs lune (https://github.com/lune-org/lune). Usage: TRACK=VibeAce tests/run.sh [output.f32]
set -e
cd "$(dirname "$0")/.."
export TRACK="${TRACK:-VibeAce}"
mkdir -p .cache
rm -f .cache/*.bin
for f in "music/$TRACK"/*.txt; do base64 -d "$f" > ".cache/$(basename "$f" .txt).bin"; done
cp src/shared/Adpcm.luau tests/simtask.luau .cache/
# "task" runs on a simulated clock in the test
sed '0,/^local Adpcm/s//local task = require(".\/simtask")\nlocal Adpcm/' src/shared/StreamPlayer.luau > .cache/StreamPlayer.luau
"${LUNE:-lune}" run tests/stream "$@"
[ "$TRACK" != VibeAce ] || "${LUNE:-lune}" run tests/client
