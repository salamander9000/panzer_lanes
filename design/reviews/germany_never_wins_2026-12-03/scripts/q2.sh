P=/data/art/work/panzer_lanes/germany_inv/proj; O=/data/art/work/panzer_lanes/germany_inv/out/base; D=/data/art/work/panzer_lanes/germany_inv
cd $D
echo start $(date +%T)
./match.sh $P $O mirror_germany --roster mirror --mirror-side germany --runs 8; echo mg $(date +%T)
./match.sh $P $O mirror_allies --roster mirror --mirror-side allies --runs 8; echo ma $(date +%T)
./match.sh $P $O sides_on --roster sides --swap on --runs 12; echo so $(date +%T)
./match.sh $P $O lanes02_sides --roster sides --swap on --map lanes_02 --runs 8; echo l2 $(date +%T)
./match.sh $P $O sides_nowaves --roster sides --swap on --waves off --runs 12; echo sn $(date +%T)
./match.sh $P $O sides_off --roster sides --swap off --runs 8; echo sf $(date +%T)
