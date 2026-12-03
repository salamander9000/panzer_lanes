P=/data/art/work/panzer_lanes/germany_inv/proj; O=/data/art/work/panzer_lanes/germany_inv/out/base; D=/data/art/work/panzer_lanes/germany_inv
cd $D
while pgrep -f "q3.sh" >/dev/null; do sleep 10; done
for sd in 2 3; do nice -n 19 godot --headless --path $P --script res://tools/probe_lanes.gd -- lanes_02 $sd 14 $O/probe_lanes_02_s$sd.json > /dev/null 2>&1; echo probe l2 s$sd $(date +%T); done
WAVES=off ./match.sh $P $O sides_nowaves_b --roster sides --swap on --runs 6 --first-run 6; echo sn2 $(date +%T)
./match.sh $P $O sides_off_b --roster sides --swap off --runs 5 --first-run 3; echo sf2 $(date +%T)
for t in 2 0 1; do (cd $P && nice -n 19 tools/batch.sh skirmish --teams 3v3 --runs 6 --seed 1 --tier $t --out $O/skirm_t$t.jsonl > $O/skirm_t$t.txt 2>&1); echo sk$t $(date +%T); done
