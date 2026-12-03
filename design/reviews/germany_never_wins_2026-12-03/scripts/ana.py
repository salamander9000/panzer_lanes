#!/usr/bin/env python3
"""ana.py <match jsonl (or parts)> ... : per-batch side/team table."""
import json, sys, glob, statistics as st, math, collections
def load(p):
    fs = [p] if glob.glob(p) and not p.endswith('.jsonl') else [p]
    out=[]
    try:
        for l in open(p):
            if l.strip(): out.append(json.loads(l))
    except FileNotFoundError:
        for f in sorted(glob.glob(p+'.part*')):
            for l in open(f):
                if l.strip(): out.append(json.loads(l))
    return sorted(out, key=lambda r:r['run'])
def ms(v):
    if not v: return "n/a"
    m=st.mean(v); s=st.stdev(v)/math.sqrt(len(v)) if len(v)>1 else 0
    return f"{m:.1f}±{1.96*s:.1f}"
def med(v): return f"{st.median(v):.0f}" if v else "-"
def report(p):
    R=load(p); n=len(R)
    if not n: print(p,'empty'); return
    r0=R[0]; print(f"### {p.split('/')[-1]}  n={n} map={r0['map']} bots={r0['bots']} roster={r0['roster']} waves={r0['waves']} min={r0['minutes']}")
    wins=collections.Counter(); 
    for r in R:
        wins[(r['outcome'], r['winner_side'], r['winner_team'])]+=1
    print("outcomes (outcome, side, team): n:", dict(wins))
    print("end_reason:", dict(collections.Counter(r['end_reason'] for r in R)), " length_s median", med([r['length_s'] for r in R]))
    # per side (key = side, in mirror both sides same so use team too)
    def agg(keyf, label):
        keys=sorted({keyf(r,t) for r in R for t in (0,1)})
        print(f"-- per {label}:")
        rows=[]
        for k in keys:
            kills=[];deaths=[];caps=[];hold=[];w5=[];w10=[];w15=[];w20=[];wd=[];wl=[];e5=[];e10=[];e15=[];tu={1:[],2:[],3:[]};reach={1:0,2:0,3:0};seatsn=0
            gold_tot=[];unspent=[];hqend=[];dfam=collections.Counter();items=collections.Counter();upg=collections.Counter();deaths_pz2=0;tank_t0=0
            dmg=[];dmgu=[];unitk=[];firstcap=[]
            for r in R:
                for t in (0,1):
                    if keyf(r,t)!=k: continue
                    S=[s for s in r['seats'] if s['team']==t]
                    kills.append(sum(s['kills'] for s in S)); deaths.append(sum(s['deaths'] for s in S))
                    dmg.append(sum(s['damage_dealt'] for s in S)); dmgu.append(sum(s['damage_units'] for s in S)); unitk.append(sum(s['unit_kills'] for s in S))
                    caps.append(sum(1 for c in r['captures'] if c[2]==t))
                    hold.append(r['depot_hold_s'][t])
                    T=r['teams'][t]; wa=T['waves_alive_by_min']
                    def at(m): return wa[m-1] if len(wa)>=m else None
                    for lst,m in ((w5,5),(w10,10),(w15,15),(w20,20)):
                        if at(m) is not None: lst.append(at(m))
                    wd.append(T['wave_units_destroyed']); wl.append(T['wave_units_lost'])
                    gold_tot.append(T['gold']['total']); 
                    for s in S:
                        seatsn+=1
                        eb=s['earned_by_min']
                        if len(eb)>=5: e5.append(eb[4])
                        if len(eb)>=10: e10.append(eb[9])
                        if len(eb)>=15: e15.append(eb[14])
                        unspent.append(s['gold_end'])
                        for tier in (1,2,3):
                            v=s['tier_up_s'].get(str(tier))
                            if v is not None: tu[tier].append(v); reach[tier]+=1
                        for it in s['items']: items[it[1]]+=1
                        for u in s['upgrades']: upg[u[1]+':'+u[2]]+=1
                    for f,c in T['deaths_by_family'].items(): dfam[f]+=c
                    hqend.append(r['hq_hp_by_min'][t][-1] if r['hq_hp_by_min'][t] else None)
                    if r['first_capture_s'] is not None: firstcap.append(r['first_capture_s'])
            print(f"[{k}] n={len(kills)}  kills {ms(kills)}  deaths {ms(deaths)}  damage_on_tanks {ms(dmg)}  dmg_units {ms(dmgu)}  unit_kills {ms(unitk)}")
            print(f"    captures/run {ms(caps)}  depot_hold_s {ms(hold)}  wave_units destroyed {ms(wd)} lost {ms(wl)}  HQ hp end {ms([h for h in hqend if h is not None])}")
            print(f"    waves alive @5/10/15/20: {ms(w5)} / {ms(w10)} / {ms(w15)} / {ms(w20)}")
            print(f"    gold earned/seat @5/10/15: {ms(e5)} / {ms(e10)} / {ms(e15)}  team gold total {ms(gold_tot)}  unspent/seat at end {ms(unspent)}")
            print(f"    tier-up s median (reached of {seatsn} seats): T1 {med(tu[1])} ({reach[1]})  T2 {med(tu[2])} ({reach[2]})  T3 {med(tu[3])} ({reach[3]})")
            print(f"    deaths by family: {dict(dfam.most_common())}")
            print(f"    items {dict(items)}  upgrades {dict(upg)}")
    agg(lambda r,t:'team%d'%t,'team index')
    agg(lambda r,t:r['sides'][t],'side') if r0['roster']=='sides' else None
    # paired per-run diff in kills (team0-team1) 
    d=[sum(s['kills'] for s in r['seats'] if s['team']==0)-sum(s['kills'] for s in r['seats'] if s['team']==1) for r in R]
    print(f"paired kills team0-team1 per run: mean {ms(d)}  team0 ahead {sum(1 for x in d if x>0)}, behind {sum(1 for x in d if x<0)}, tie {sum(1 for x in d if x==0)}")
    if r0['roster']=='sides':
        d=[]
        for r in R:
            g=[t for t in (0,1) if r['sides'][t]=='germany'][0]
            d.append(sum(s['kills'] for s in r['seats'] if s['team']==g)-sum(s['kills'] for s in r['seats'] if s['team']!=g))
        print(f"paired kills germany-allies per run: mean {ms(d)}  germany ahead {sum(1 for x in d if x>0)}, behind {sum(1 for x in d if x<0)}, tie {sum(1 for x in d if x==0)}")
        for sw in (False,True):
            dd=[x for x,r in zip(d,R) if r['swapped']==sw]
            if dd: print(f"   swapped={sw}: germany-allies kills mean {ms(dd)} (n={len(dd)})")
for p in sys.argv[1:]: report(p); print()
