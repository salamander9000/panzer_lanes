import json,sys,statistics as st
for f in sys.argv[1:]:
    d=json.load(open(f)); print('###',f.split('/')[-1],'map',d['map'],'end_tick',d['end_tick'])
    for s in d['seats']:
        pos=s['pos']; al=s['alive']
        # per minute (4 samples per minute at 15s)
        zs=[]
        for m in range(0,len(pos),4):
            c=[pos[i][1] for i in range(m,min(m+4,len(pos))) if al[i]]
            zs.append(f"{st.mean(c):6.0f}" if c else "  dead")
        xs=[]
        for m in range(0,len(pos),4):
            c=[pos[i][0] for i in range(m,min(m+4,len(pos))) if al[i]]
            xs.append(f"{st.mean(c):5.0f}" if c else " dead")
        allz=[p[1] for p,a in zip(pos,al) if a]
        print(f"seat{s['seat']} team{s['team']} slot{s['slot']} {s['role']:6} lane{s['lane']} lat{s['lateral']:+.1f} {s['tank']:6} meanz {st.mean(allz):6.1f} |z|<20 share? north(z<-30) {sum(1 for z in allz if z<-30)}/{len(allz)} south(z>30) {sum(1 for z in allz if z>30)}")
        print("   mean z/min:", ' '.join(zs)); print("   mean x/min:", ' '.join(xs))
        print("   stuck",s['stuck'],"at",s['stuck_at'])
