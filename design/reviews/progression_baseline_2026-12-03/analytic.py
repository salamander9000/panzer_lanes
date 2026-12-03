#!/usr/bin/env python3
"""Part 1: analytic tables from /data (read-only). Usage: analytic.py > analytic.md"""
import json, glob, math, os, sys
D = '/data/panzer_lanes/data'
R = json.load(open(f'{D}/rules/armour.json'))
CURVE = R['damage_curve']; CHIP = R['chip_mult']; HEMIN = R['he_min_mult']
FM = R['face_damage_mult']; EFFCAP = R['eff_cap_mult']; RICO = R['ricochet_deg']; HRICO = R['heat_ricochet_deg']; OVM = R['overmatch_ratio']
SPREAD = R['pen_spread_frac']
guns = {os.path.basename(f)[:-5]: json.load(open(f)) for f in glob.glob(f'{D}/guns/*.json')}
tanks = {}
for f in glob.glob(f'{D}/tanks/*/*.json'):
    t = json.load(open(f)); tanks[t['id']] = t

def curve(r):
    if r >= CURVE[0][0]: return CURVE[0][1]
    for i in range(1, len(CURVE)):
        hi, lo = CURVE[i-1], CURVE[i]
        if r >= lo[0]:
            return lo[1] + (hi[1]-lo[1])*(r-lo[0])/(hi[0]-lo[0])
    return -1.0

def resolve(pen, mm, slope_deg, h_deg, dmg, face, kind):
    cos_t = math.cos(math.radians(h_deg))*math.cos(math.radians(slope_deg))
    eff = mm*EFFCAP
    if cos_t > 1e-6: eff = min(mm/cos_t, eff)
    theta = math.degrees(math.acos(min(1, max(0, cos_t))))
    r = pen/eff
    res, mult = 'pen', 1.0
    if kind == 'he':
        if r < 1: res, mult = 'partial', max(curve(r), HEMIN)
    else:
        rico = HRICO if kind == 'heat' else RICO
        if theta > rico and pen < OVM*mm: res, mult = 'ricochet', 0
        elif r >= 1: pass
        else:
            m = curve(r)
            if m < 0: res, mult = 'chip', CHIP
            else: res, mult = 'partial', m
    fm = FM[face] if (face == 'front' or h_deg < R['face_bonus_max_angle_deg'] or face == 'roof') else FM['front']
    return res, eff, r, round(dmg*mult*fm)

def gun_info(gid):
    g = guns[gid]; kind = g.get('default_ammo', 'ap'); a = g['ammo'][kind]
    pen = a['pen_mm']; dmg = g['damage']*a['damage_mult']
    mag = g.get('magazine')
    if mag:
        cyc = (mag['rounds']-1)*mag['interval_s'] + g['reload_s']
        dps = mag['rounds']*dmg/cyc
    else:
        cyc = g['reload_s']; dps = dmg/cyc
    return dict(id=gid, kind=kind, pen=pen, dmg=dmg, reload=g['reload_s'], dps=dps, mag=mag, cyc=cyc, arcing=bool(g.get('arcing')), speed=g['shell_speed_mps'], rng=g['max_range_m'], extra_ammo={k: v['pen_mm'] for k, v in g['ammo'].items() if k != kind})

def eff_of(arm):
    return arm['mm']/math.cos(math.radians(arm['slope_deg']))

def configs(t):
    out = []
    if 'configurations' in t:
        for c in t['configurations']:
            if c.get('planned'): continue
            for gg in c['guns']:
                out.append((c['id'], gg['gun'], bool(c.get('stock')) and bool(gg.get('stock')), c.get('price', 0), c.get('role', t['role']), c))
    else:
        out.append(('stock', t['gun'], True, 0, t['role'], {}))
    return out

def ttk(g, hp, dmg):
    """seconds to kill if every shot hits, first shot at t=0; (shots, secs)"""
    if dmg <= 0: return None, None
    shots = math.ceil(hp/dmg)
    if g['mag']:
        n = g['mag']['rounds']; iv = g['mag']['interval_s']; rl = g['reload']
        full, rem = divmod(shots-1, n)
        return shots, full*((n-1)*iv+rl) + rem*iv
    return shots, (shots-1)*g['reload']

def spread_mean(g, mm, slope, h, face):
    # mean damage over pen uniform +-SPREAD
    N = 201; tot = 0
    for i in range(N):
        pen = g['pen']*(1+SPREAD*(2*i/(N-1)-1))
        tot += resolve(pen, mm, slope, h, g['dmg'], face, g['kind'])[3]
    return tot/N

def shot(g, t, face, h=0.0):
    arm = t['armour']
    if face == 'roof':
        mm, slope = arm['roof_mm'], 0
    else:
        mm, slope = arm[face]['mm'], arm[face]['slope_deg']
    res, eff, r, dmg = resolve(g['pen'], mm, slope, h, g['dmg'], face, g['kind'])
    sm = spread_mean(g, mm, slope, h, face)
    shots, secs = ttk(g, t['hp'], dmg)
    shots_s, secs_s = ttk(g, t['hp'], sm)
    return dict(res=res, eff=eff, r=r, dmg=dmg, sm=sm, shots=shots, secs=secs, shots_sm=math.ceil(t['hp']/sm) if sm > 0 else None)

def main():
    p = print
    p('# Part 1: analytic tables (no sim; from data/ at main)\n')
    p('Damage curve %s, chip %.2f, HE floor %.2f, face mult %s, pen spread +-%d %%. Square-on = horizontal impact angle 0, so the effective plate is mm / cos(slope); no tank here ricochets square-on (the steepest slope is 60 deg < 70). "dps" = damage x ammo mult / reload; magazine guns over the full cycle ((rounds-1) x interval + reload).\n' % (CURVE, CHIP, HEMIN, FM, SPREAD*100))
    p('## 1a. Every built tank / configuration / gun\n')
    p('| tier | tank | config (gun) | role | price tank+cfg | HP | front eff mm (mm@deg) | side eff | rear eff | roof | gun dmg | reload s | dps | pen mm | ammo | arcing | shell m/s | range m |')
    p('|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|')
    rows = []
    for tid, t in tanks.items():
        for cid, gid, stock, cp, role, c in configs(t):
            g = gun_info(gid); a = t['armour']
            hp = c.get('hp', t['hp'])
            rows.append((t['tier'], t['side'], tid, cid, gid, stock, cp, role, t, a, hp, g))
    rows.sort(key=lambda x: (x[0], x[1] != 'germany', x[2], not x[5]))
    for tier, side, tid, cid, gid, stock, cp, role, t, a, hp, g in rows:
        fe = eff_of(a['front']); se = eff_of(a['side']); re_ = eff_of(a['rear'])
        extra = (' (+apcr %d)' % g['extra_ammo']['apcr']) if 'apcr' in g['extra_ammo'] else ''
        p('| %d | %s%s%s | %s%s (%s) | %s | %s+%s | %d | %.0f (%d@%d) | %.0f (%d@%d) | %.0f (%d@%d) | %d | %.0f | %.1f | %.1f | %d%s | %s | %s | %d | %d |' % (
            tier, tid, ' (G)' if side == 'germany' else ' (A)', '' if tid != 'pz4h' else ' [not in roster]', cid, '*' if stock else '', gid, role, t.get('price') or 0, cp, hp,
            fe, a['front']['mm'], a['front']['slope_deg'], se, a['side']['mm'], a['side']['slope_deg'], re_, a['rear']['mm'], a['rear']['slope_deg'], a['roof_mm'],
            g['dmg'], g['reload'], g['dps'], g['pen'], extra, g['kind'], 'yes' if g['arcing'] else '', g['speed'], g['rng']))
    p('\n(* = stock configuration/gun. Tank kits (`armour_add`): see data/kits; not in the matrices.)\n')
    p('### Nominal dps by tier, stock guns\n')
    p('| tier | tank (stock gun) | dps | dmg | reload | pen |')
    p('|---|---|---|---|---|---|')
    for tier, side, tid, cid, gid, stock, cp, role, t, a, hp, g in rows:
        if stock and tid != 'pz4h':
            p('| %d | %s | %.1f | %.0f | %.1f | %d |' % (tier, tid, g['dps'], g['dmg'], g['reload'], g['pen']))
    # matrices
    pairs = {0: (['pz2'], ['stuart']), 1: (['pz3', 'stug3'], ['crusader', 'matilda2']), 2: (['pz4g', 'jagdpanzer_iv', 'brummbaer', 'luchs'], ['m4_75', 'm10', 'm24', 'churchill']), 3: (['panther', 'tiger1', 'jagdpanther'], ['comet', 'pershing', 'm36'])}
    stockgun = {}
    for tid, t in tanks.items():
        for cid, gid, stock, *_ in configs(t):
            if stock: stockgun[tid] = gid
    for face in ('front', 'side'):
        p('\n## 1b. Gun vs %s, square-on, same tier, stock guns (every shot hits)\n' % face.upper())
        p('Cells: result / dmg per shot (nominal pen; mean with +-10 % pen spread in brackets) / shots to kill (nominal; with spread) / TTK s (first shot at 0).  r = pen / effective mm.\n')
        for tier, (ger, al) in pairs.items():
            p('\n### Tier %d\n' % tier)
            p('| attacker (gun, pen, dmg, reload) | defender (HP, %s eff mm) | r | result | dmg/shot (spread-mean) | shots to kill | TTK s |' % face)
            p('|---|---|---|---|---|---|---|')
            for A, B in [(a_, b_) for a_ in ger for b_ in al] + [(a_, b_) for a_ in al for b_ in ger]:
                g = gun_info(stockgun[A]); t = tanks[B]
                s = shot(g, t, face)
                p('| %s (%s, %d, %d, %.1fs) | %s (%d HP, %.0f) | %.2f | %s | %d (%.0f) | %s (%s) | %s |' % (
                    A, g['id'], g['pen'], g['dmg'], g['reload'], B, t['hp'], s['eff'], s['r'], s['res'], s['dmg'], s['sm'],
                    s['shots'] if s['shots'] else 'inf', s['shots_sm'] if s['shots_sm'] else 'inf', ('%.1f' % s['secs']) if s['secs'] is not None else 'inf'))
    # non-stock guns vs fronts of a typical set
    p('\n## 1c. Non-stock guns vs the front, same layout (square-on, every shot hits)\n')
    p('| attacker gun | vs | r | result | dmg (spread-mean) | shots | TTK s |')
    p('|---|---|---|---|---|---|---|')
    for gid, foes in [('kwk40_l48', ['m4_75', 'm24', 'churchill', 'comet']), ('kwk37_l24', ['m4_75', 'm24', 'churchill', 'comet']), ('kwk39_l60', ['crusader', 'matilda2', 'stuart']), ('kwk37_l24 ', ['crusader', 'matilda2', 'stuart']),
                     ('kwk36_l45_37', ['stuart', 'crusader']), ('kwk38_l55_20', ['stuart', 'crusader']), ('m1a1_76', ['pz4g', 'panther', 'tiger1']), ('m3_75', ['pz4g', 'panther', 'tiger1'])]:
        gi = gun_info(gid.strip())
        for B in foes:
            s = shot(gi, tanks[B], 'front')
            p('| %s | %s | %.2f | %s | %d (%.0f) | %s | %s |' % (gid.strip(), B, s['r'], s['res'], s['dmg'], s['sm'], s['shots'], ('%.1f' % s['secs']) if s['secs'] is not None else 'inf'))
    p('\n## 1d. Roof hit (arcing guns), horizontal factor 30 deg from vertical, plate = roof_mm (slope 0)\n')
    p('| gun (pen, dmg) | defender | roof mm | result | dmg | shots | TTK s |')
    p('|---|---|---|---|---|---|---|')
    for gid in ('kwk37_l24', 'kwk_105_pz4', 'stuh43_150', 'qf75'):
        gi = gun_info(gid)
        for B in ('churchill', 'm4_75', 'm24', 'pershing', 'tiger1', 'panther'):
            s = shot(gi, tanks[B], 'roof', 30)
            p('| %s (%d, %d) | %s | %d | %s | %d | %s | %s |' % (gid, gi['pen'], gi['dmg'], B, tanks[B]['armour']['roof_mm'], s['res'], s['dmg'], s['shots'], ('%.1f' % s['secs']) if s['secs'] is not None else 'inf'))
    p('\n## 1e. Which guns hurt each front (r >= 1 = full pen), tier 2 and 3 fronts, all guns, nominal pen\n')
    ordered = sorted(guns, key=lambda k: guns[k]['ammo'][guns[k].get('default_ammo', 'ap')]['pen_mm'])
    tgt = ['churchill', 'm4_75', 'm10', 'm24', 'comet', 'pershing', 'm36', 'pz4g', 'jagdpanzer_iv', 'brummbaer', 'luchs', 'panther', 'tiger1', 'jagdpanther']
    p('| gun (pen, dmg) | ' + ' | '.join('%s %.0f' % (b, eff_of(tanks[b]['armour']['front'])) for b in tgt) + ' |')
    p('|---|' + '---|'*len(tgt))
    for gid in ordered:
        gi = gun_info(gid)
        cells = []
        for b in tgt:
            s = shot(gi, tanks[b], 'front')
            cells.append('%s %d' % ({'pen': 'P', 'partial': 'p', 'chip': 'c', 'ricochet': 'R'}[s['res']], s['dmg']))
        p('| %s (%d, %d) | %s |' % (gid, gi['pen'], gi['dmg'], ' | '.join(cells)))
    p('\n(P = penetration, p = partial, c = chip, R = ricochet, number = damage per hit incl. front face mult 0.8, spread off.)')
main()
