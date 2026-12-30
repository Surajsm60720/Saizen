#!/bin/bash
# Serialize native builds that share .nitro/build.
cd "$(dirname "$0")/.." || exit 1
source scripts/env.sh
until mkdir .work/build.lock 2>/dev/null; do
  if [ -f .work/build.lock/pid ] && ! kill -0 "$(cat .work/build.lock/pid)" 2>/dev/null; then rm -f .work/build.lock/pid; rmdir .work/build.lock; fi
  sleep 3
done
echo $$ > .work/build.lock/pid
trap 'rm -f .work/build.lock/pid; rmdir .work/build.lock' EXIT
"$@"
