#!/usr/bin/env bash
# usage: duel.sh <projdir> <outdir> <tag> <a> <b> <swap> [extra...]
P=$1; O=$2; T=$3; A=$4; B=$5; S=$6; shift 6
mkdir -p $O
cd $P && nice -n 19 tools/batch.sh duel --a $A --b $B --runs 100 --seed 1 --start headon --level normal --swap $S --out $O/duel_$T.jsonl "$@" > $O/duel_$T.txt 2>&1
