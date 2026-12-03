#!/usr/bin/env bash
# usage: match.sh <projdir> <outdir> <tag> [batch match options...]
P=$1; O=$2; T=$3; shift 3
mkdir -p $O
cd $P && nice -n 19 tools/batch.sh match --bots 3v3 --waves ${WAVES:-light} --range short --minutes 20 --seed 1 --jobs 3 --out $O/match_$T.jsonl "$@" > $O/match_$T.txt 2>&1
