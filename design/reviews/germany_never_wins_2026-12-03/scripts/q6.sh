P=/data/art/work/panzer_lanes/germany_inv/proj_uswap; O=/data/art/work/panzer_lanes/germany_inv/out/uswap; D=/data/art/work/panzer_lanes/germany_inv
cd $D
while pgrep -f "q5.sh" >/dev/null; do sleep 10; done
./match.sh $P $O sides_on_unitswap --roster sides --swap on --runs 12; echo uswap $(date +%T)
