P=/data/art/work/panzer_lanes/germany_inv/proj_stag; O=/data/art/work/panzer_lanes/germany_inv/out/stag; D=/data/art/work/panzer_lanes/germany_inv
cd $D
while pgrep -f "q4.sh" >/dev/null; do sleep 10; done
for q in "m4_mirror_off m4_75 m4_75 off" "pz4g_pz4g_off pz4g pz4g off" "stuart_mirror_off stuart stuart off" "m4_pz4h_off m4_75 pz4h off" "pz4h_m4_off pz4h m4_75 off"; do
  set -- $q; ./duel.sh $P $O $1 $2 $3 $4 &
  if [ $(jobs -r | wc -l) -ge 2 ]; then wait -n; fi
done; wait; echo duels $(date +%T)
./match.sh $P $O sides_on --roster sides --swap on --runs 12; echo sides $(date +%T)
