#!/usr/bin/env python3
import json, sys, statistics, collections, glob
files = sys.argv[1:] or sorted(glob.glob('/tmp/opencode/pl-baseline/match_lanes01_3v3_light*.jsonl'))
runs = []
for f in files:
    runs += [json.loads(l) for l in open(f)]
seats = []
for r in runs:
    for i, s in enumerate(r['seats']):
        s = dict(s); s['_run'] = r['run']; s['_seed'] = r['seed']; seats.append(s)
def q(v, p):
    v = sorted(v)
    if not v: return None
    k = (len(v)-1)*p; lo = int(k); hi = min(lo+1, len(v)-1)
    return v[lo]+(v[hi]-v[lo])*(k-lo)
def ms(v, f='%.0f'):
    if not v: return '-'
    return (f+' ('+f+'-'+f+')') % (q(v, .5), q(v, .25), q(v, .75))
P = print
P('# Part 3: lane match economy and XP (3v3, lanes_01, waves light, 20 min, normal bots)\n')
P('Runs: %d (%s), seats: %d. Outcomes: %s. End reasons %s.\n' % (len(runs), ', '.join(str(r['seed']) for r in runs), len(seats), dict(collections.Counter(r['outcome'] for r in runs)), dict(collections.Counter(r['end_reason'] for r in runs))))
P('Cells: median (p25-p75) over seats.\n')
P('## Gold earned since start (cumulative; = gold + spent - start gold), per seat\n')
P('| group | n seats | min 3 | min 5 | min 8 | min 12 | min 16 | min 20 |')
P('|---|---|---|---|---|---|---|---|')
def grp(name, sel):
    ss = [s for s in seats if sel(s)]
    cells = []
    for m in (3, 5, 8, 12, 16, 20):
        cells.append(ms([s['earned_by_min'][m-1] for s in ss if len(s['earned_by_min']) >= m]))
    P('| %s | %d | %s |' % (name, len(ss), ' | '.join(cells)))
grp('all', lambda s: True)
for side in ('germany', 'allies'): grp(side, lambda s, side=side: s['side'] == side)
for role in ('heavy', 'medium', 'td'): grp('role ' + role, lambda s, role=role: s['role'] == role)
P('\nIncome rate (gold / min) between marks, all seats median: ', end='')
marks = (0, 3, 5, 8, 12, 16, 20)
rates = []
for a, b in zip(marks, marks[1:]):
    v = [((s['earned_by_min'][b-1] - (s['earned_by_min'][a-1] if a else 0))/(b-a)) for s in seats if len(s['earned_by_min']) >= b]
    rates.append('min %d-%d: %.0f' % (a, b, q(v, .5)))
P('; '.join(rates))
P('\n## Gold sources over the whole 20 min (per seat, gold events + passive)\n')
P('| source | median (p25-p75) per seat | share of total | per-minute median |')
P('|---|---|---|---|')
tot = sum(sum(s['gold_reasons'].values()) for s in seats)
for k in ('wave', 'bounty', 'assist', 'depot', 'passive'):
    v = [s['gold_reasons'].get(k, 0) for s in seats]
    P('| %s | %s | %.0f %% | %.1f |' % (k, ms(v), 100*sum(v)/tot, q(v, .5)/20))
v = [s['earned_end'] for s in seats]; P('| **total** | %s | | %.1f |' % (ms(v), q(v, .5)/20))
P('\n## Unspent gold (gold held at the minute mark) and gold at the end\n')
P('| min 3 | min 5 | min 8 | min 12 | min 16 | min 20 | end |')
P('|---|---|---|---|---|---|---|')
P('| %s | %s |' % (' | '.join(ms([s['gold_by_min'][m-1] for s in seats if len(s['gold_by_min']) >= m]) for m in (3, 5, 8, 12, 16, 20)), ms([s['gold_end'] for s in seats])))
P('\n## Tier-ups (first tank of that tier bought, seconds), and what is bought\n')
for side in ('germany', 'allies', 'all'):
    ss = [s for s in seats if side == 'all' or s['side'] == side]
    P('- %s (%d seats): ' % (side, len(ss)) + '; '.join('T%s: %s s (reached %d/%d)' % (t, ms([s['tier_up_s'][t] for s in ss if t in s['tier_up_s']]), sum(1 for s in ss if t in s['tier_up_s']), len(ss)) for t in ('1', '2', '3')))
P('\nFinal tank (tank_end) count: %s' % dict(collections.Counter('%s/%s' % (s['side'][:3], s['tank_end']) for s in seats).most_common()))
ups = collections.Counter(); items = collections.Counter()
for s in seats:
    for u in s['upgrades']: ups[u[1]+':'+u[2]] += 1
    for i in s['items']: items[i[1]] += 1
P('Upgrades bought (all seats, %d seats): %s' % (len(seats), dict(ups.most_common())))
P('Items bought: %s' % dict(items.most_common()))
P('Seats that bought no upgrade: %d; no item: %d' % (sum(1 for s in seats if not s['upgrades']), sum(1 for s in seats if not s['items'])))
P('Tank purchases per seat (median): %s ; first purchases (median s): ' % q([len(s['tanks_bought']) for s in seats], .5) + ms([s['tanks_bought'][0][0] for s in seats if s['tanks_bought']]))
tier_path = collections.Counter()
for s in seats: tier_path[' > '.join(b[1] for b in s['tanks_bought'])] += 1
P('Purchase paths: ')
for k, v in tier_path.most_common(12): P('  - %s: %d' % (k, v))
P('\n## Crew XP (instrumented copy: crew_xp events)\n')
if 'xp_by_min' in seats[0]:
    P('Crew XP earned cumulative at minute (median per seat): ')
    P('| min 3 | min 5 | min 8 | min 12 | min 16 | min 20 |'); P('|---|---|---|---|---|---|')
    P('| %s |' % ' | '.join(ms([s['xp_by_min'][m-1] for s in seats]) for m in (3, 5, 8, 12, 16, 20)))
    P('\nXP per minute of play, over the whole match: median %s ; crew level at end %s' % (ms([s['xp_total']/20 for s in seats], '%.1f'), ms([s['crew_level'] for s in seats], '%.0f')))
    P('\n| source | XP per seat (median, p25-p75) | share of all XP | XP / min mean |'); P('|---|---|---|---|')
    srcs = ['damage', 'kill', 'assist', 'wave_kill', 'depot_capture']
    allx = sum(s['xp_total'] for s in seats)
    for k in srcs:
        v = [s['xp_by_reason'].get(k, 0) for s in seats]
        P('| %s | %s | %.0f %% | %.2f |' % (k, ms(v, '%.0f'), 100*sum(v)/allx, sum(v)/len(seats)/20))
    P('\nXP per minute of play by tier of the tank held (xp earned while holding a tier-T tank / minutes held; seats that held it)\n')
    P('| tier | seats | minutes held (median) | XP/min median (p25-p75) | XP/min mean | damage | kill | assist | wave_kill | depot_capture (XP/min mean, by source) |'); P('|---|---|---|---|---|---|---|---|---|---|')
    for t in ('0', '1', '2', '3'):
        ss = [s for s in seats if s['ticks_by_tier'].get(t, 0) > 1800]
        if not ss: continue
        mins = [s['ticks_by_tier'][t]/1800 for s in ss]
        rate = [sum(s['xp_by_tier'].get(t, {}).values())/(s['ticks_by_tier'][t]/1800) for s in ss]
        bysrc = []
        for k in srcs:
            bysrc.append('%.1f' % (sum(s['xp_by_tier'].get(t, {}).get(k, 0) for s in ss)/sum(mins)))
        P('| T%s | %d | %.1f | %s | %.1f | %s |' % (t, len(ss), q(mins, .5), ms(rate, '%.1f'), sum(sum(s['xp_by_tier'].get(t, {}).values()) for s in ss)/sum(mins), ' | '.join(bysrc)))
    P('\n(minutes held include time dead and in the shop/recall; the tier is the tank held at the moment of the XP event.)')
P('\n## Match-level\n')
P('| metric | value |'); P('|---|---|')
P('| match length s | %s |' % ms([r['length_s'] for r in runs]))
P('| first shot s / first tank hit s | %s / %s |' % (ms([r['first_shot_s'] for r in runs if r['first_shot_s']], '%.0f'), ms([r['first_tank_hit_s'] for r in runs if r['first_tank_hit_s']], '%.0f')))
fc = [r['first_capture_s'] for r in runs if r['first_capture_s'] is not None]
P('| runs with a depot capture | %d / %d (first at %s s) |' % (len(fc), len(runs), ms(fc)))
P('| HQ destroyed | %d / %d |' % (sum(1 for r in runs if any(x is not None for x in r['hq_destroyed_s'])), len(runs)))
P('| HQ hp at end (team 0 / team 1) | %s |' % '; '.join('%d/%d' % (r['hq_hp_by_min'][0][-1], r['hq_hp_by_min'][1][-1]) for r in runs))
P('| kills per run (all tanks) | %s |' % ms([sum(s['kills'] for s in r['seats']) for r in runs]))
P('| deaths per seat (20 min) | %s |' % ms([s['deaths'] for s in seats], '%.0f'))
P('| deaths to wave units / structures per seat | %s |' % ms([s['deaths_to_units'] for s in seats], '%.0f'))
P('| gold lead at min 8 (team0 - team1) | %s |' % ', '.join(str(r['gold_lead_8min']) for r in runs))
for side in ('germany', 'allies'):
    ss = [s for s in seats if s['side'] == side]
    P('| %s: kills / deaths / assists / dmg dealt per seat (median) | %.0f / %.0f / %.0f / %.0f |' % (side, q([s['kills'] for s in ss], .5), q([s['deaths'] for s in ss], .5), q([s['assists'] for s in ss], .5), q([s['damage_dealt'] for s in ss], .5)))
    P('| %s: total kills / deaths in all runs | %d / %d |' % (side, sum(s['kills'] for s in ss), sum(s['deaths'] for s in ss)))
P('| side kills allies vs germany (sum) | %d vs %d |' % (sum(s['kills'] for s in seats if s['side'] == 'allies'), sum(s['kills'] for s in seats if s['side'] == 'germany')))
P('| team kills allied wins of kill exchange | %d / %d runs |' % (sum(1 for r in runs if sum(s['kills'] for s in r['seats'] if s['side'] == 'allies') > sum(s['kills'] for s in r['seats'] if s['side'] == 'germany')), len(runs)))
P('\n## Snowball (gold lead at min 8 vs kills at end), runs: %d' % len(runs))
lead_ok = 0; n = 0
for r in runs:
    if r['gold_lead_8min'] is None: continue
    k0 = sum(s['kills'] for s in r['seats'] if s['team'] == 0); k1 = sum(s['kills'] for s in r['seats'] if s['team'] == 1)
    if k0 == k1 or r['gold_lead_8min'] == 0: continue
    n += 1; lead_ok += (r['gold_lead_8min'] > 0) == (k0 > k1)
P('Leader at min 8 also has more kills at 20 min: %d / %d (no match ended, so there is no win to predict).' % (lead_ok, n))
