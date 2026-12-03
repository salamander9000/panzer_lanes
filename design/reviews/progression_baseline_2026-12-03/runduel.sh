#!/usr/bin/env bash
# usage: runduel.sh "name|args"  ; RUNS, SEED env
IFS='|' read -r name args <<< "$1"
cd /data/art/work/balance/baseline
nice -n 19 tools/batch.sh duel $args --runs ${RUNS:-100} --seed ${SEED:-1} --start headon --level normal --out /tmp/opencode/pl-baseline/duels/$name.jsonl > /tmp/opencode/pl-baseline/duels/$name.txt 2>&1
