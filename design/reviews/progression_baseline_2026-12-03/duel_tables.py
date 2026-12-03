#!/usr/bin/env python3
import json, glob, os, math, statistics, collections, sys
def wilson(k, n, z=1.96):
    if n == 0: return (0, 0)
    p = k/n; d = 1+z*z/n
    c = (p+z*z/(2*n))/d; h = z*math.sqrt(p*(1-p)/n+z*z/(4*n*n))/d
    return (max(0, c-h), min(1, c+h))
def load(path):
    return [json.loads(l) for l in open(path)]
def side(lines, key):
    res = collections.Counter(); faces = collections.Counter(); hits = shots = kills = 0; roof = 0; dmg_by = collections.Counter(); over = 0
    for d in lines:
        s = d[key]
        shots += s['shots']; hits += s['hits']; kills += s['kills']; roof += s.get('roof_hits', 0)
        for k, v in s['results'].items(): res[k] += v
        for k, v in s['hits_by'].items(): faces[k.split('_', 1)[1] if '_' in k else k] += v
        for k, v in s.get('damage_by_result', {}).items(): dmg_by[k] += v
    return dict(res=res, faces=faces, hits=hits, shots=shots, kills=kills, roof=roof, dmg_by=dmg_by)
def pct(c, tot, k): return 100*c.get(k, 0)/tot if tot else 0
def row(name, lines):
    n = len(lines)
    wa = sum(1 for d in lines if d['winner'] == 'a'); wb = sum(1 for d in lines if d['winner'] == 'b'); dr = n-wa-wb
    ttk = [d['ttk_s'] for d in lines if d['ttk_s'] is not None]
    A = side(lines, 'a'); B = side(lines, 'b')
    lo, hi = wilson(wa, n)
    out = dict(name=name, n=n, wa=wa, wb=wb, dr=dr, lo=lo*100, hi=hi*100, ttk=statistics.median(ttk) if ttk else None,
               ttk_p25=statistics.quantiles(ttk, n=4)[0] if len(ttk) > 3 else None, ttk_p75=statistics.quantiles(ttk, n=4)[2] if len(ttk) > 3 else None,
               tank_a=lines[0]['tank_a'], tank_b=lines[0]['tank_b'], la=lines[0]['loadout_a'], lb=lines[0]['loadout_b'], A=A, B=B,
               seat0=sum(1 for d in lines if (d['winner'] == 'a' and d['seat_of_a'] == 0) or (d['winner'] == 'b' and d['seat_of_a'] == 1))/max(1, wa+wb)*100)
    # win by seat
    return out
def fmt_side(S):
    t = S['hits']
    if not t: return 'no hits'
    r = S['res']; f = S['faces']
    face = '/'.join('%.0f' % pct(f, t, k) for k in ('front', 'side', 'rear', 'roof'))
    spk = ('%.1f' % (S['shots']/S['kills'])) if S['kills'] else '-'
    return 'pen %.0f / par %.0f / chip %.0f / ric %.0f ; F/S/R/roof %s ; shots/kill %s' % (pct(r, t, 'pen'), pct(r, t, 'partial'), pct(r, t, 'chip'), pct(r, t, 'ricochet'), face, spk)
if __name__ == '__main__':
    d = sys.argv[1] if len(sys.argv) > 1 else '/tmp/opencode/pl-baseline/duels'
    rows = []
    for f in sorted(glob.glob(d+'/*.jsonl')):
        if 'lines:' not in open(f[:-6]+'.txt').read(): continue
        ls = load(f)
        if ls: rows.append(row(os.path.basename(f)[:-6], ls))
    groups = collections.OrderedDict()
    for r in rows: groups.setdefault(r['name'].split('_')[0], []).append(r)
    titles = {'t0': 'Tier 0 (stock, head-on)', 't1': 'Tier 1', 't2': 'Tier 2', 't3': 'Tier 3', 'x': 'Cross tier (stock vs stock)', 'lo': 'Non-stock guns'}
    for g in ('t0', 't1', 't2', 't3', 'x', 'lo'):
        if g not in groups: continue
        print('\n### %s\n' % titles[g])
        print('| A (G) vs B | n | A wins | A win % [95 % CI] | B wins | draws | TTK s med (p25-p75) | A hits: result % ; face % F/S/R/roof ; shots per kill | B hits: result % ; face % F/S/R/roof ; shots per kill |')
        print('|---|---|---|---|---|---|---|---|---|')
        for r in groups[g]:
            la = '' if not any(r['la'].get(k) for k in ('configuration', 'gun')) else ' [%s]' % r['la'].get('configuration', '')
            lb = '' if not any(r['lb'].get(k) for k in ('configuration', 'gun')) else ' [%s]' % r['lb'].get('configuration', '')
            tt = '%.1f (%.1f-%.1f)' % (r['ttk'], r['ttk_p25'], r['ttk_p75']) if r['ttk'] is not None and r['ttk_p25'] is not None else ('%.1f' % r['ttk'] if r['ttk'] else '-')
            print('| %s%s vs %s%s | %d | %d | %.0f [%.0f-%.0f] | %d | %d | %s | %s | %s |' % (r['tank_a'], la, r['tank_b'], lb, r['n'], r['wa'], 100*r['wa']/r['n'], r['lo'], r['hi'], r['wb'], r['dr'], tt, fmt_side(r['A']), fmt_side(r['B'])))
