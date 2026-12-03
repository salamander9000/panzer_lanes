P=/data/art/work/panzer_lanes/germany_inv/proj; O=/data/art/work/panzer_lanes/germany_inv/out/base; D=/data/art/work/panzer_lanes/germany_inv
cd $D
while pgrep -f "q2.sh" >/dev/null; do sleep 10; done
echo start $(date +%T)
WAVES=off ./match.sh $P $O sides_nowaves --roster sides --swap on --runs 12; echo sn $(date +%T)
# lane probes (1 process each)
for map in lanes_02 lanes_01; do nice -n 19 godot --headless --path $P --script res://tools/probe_lanes.gd -- $map 1 14 $O/probe_$map.json > $O/probe_$map.log 2>&1; echo probe $map $(date +%T); done
