#!/usr/bin/env python3
"""Draft numbers of the progression overhaul (design/specs/progression_overhaul.md): writes the generated tables into that
spec (between its "generated" markers) and the browsable page review/progression_overhaul_2026-12-03/01_techtree.html.
The numbers live in progression_draft_data.py. Run: python3 design/proposals/tools/progression_draft.py
Once the overhaul is built, data/ is the truth and this draft is only history."""
import html, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
from progression_draft_data import *

E = html.escape
ROLE = {"light": "light", "medium": "medium", "heavy": "heavy", "td": "tank destroyer", "td_casemate": "tank destroyer (casemate)"}
SHELL = {"ap": "AP", "he": "HE", "heat": "HEAT"}
STATUS = {"real": ("real", "Series production"), "proto": ("prototype", "Prototype, pilot or documented proposal"),
          "field": ("field mod", "Field modification"), "inv": ("invented", "Invented for the game")}
SLOT = {"stock": "starts with", "main": "upgrade", "side": "option"}
ALL = ("stock", "main", "side")
by = {t["id"]: t for t in TANKS}

def chip(status, model):
    out = f'<span class="chip s-{status}" title="{E(STATUS[status][1])}">{STATUS[status][0]}</span>'
    if model == "new": out += '<span class="chip m-new" title="Needs a new model part">new model part</span>'
    return out

def cost_html(tank, cls):
    if cls is None: return '<div class="cost free">included</div>'
    xp, gold = cost(tank, cls)
    return f'<div class="cost">{xp} XP + {gold} gold</div>'

def hull_box(tank, i, step):
    name, f, s, r, status, model, cls, note = step
    roof = ""
    if "roof kit" in name.lower(): roof = '<div class="stat">roof 8 → 20 mm</div>'
    return (f'<div class="box"><div class="bname">{E(name)}</div>'
            f'<div class="stat"><b>{f}</b> / {s} / {r} mm</div><div class="stat">{hp_at(tank, i)} HP</div>{roof}'
            f'{cost_html(tank, cls)}<div class="chips">{chip(status, model)}</div>'
            + (f'<div class="note">{E(note)}</div>' if note else "") + '</div>')

def gun_stats(tank, g, dmg=None, pen=None, shell=None):
    dmg = g["dmg"] if dmg is None else dmg; pen = g["pen"] if pen is None else pen; shell = g["shell"] if shell is None else shell
    rl = reload_of(tank, g)
    d = dict(g, dmg=dmg)
    if g.get("mag"):
        n, iv = g["mag"]
        return f'{n} × <b>{dmg}</b> dmg · reload {rl:.1f} s · <b>{dps(d, tank):.0f}</b> DPS · pen <b>{pen}</b> · {SHELL[shell]}'
    return f'<b>{dmg}</b> dmg · {rl:.1f} s · <b>{dps(d, tank):.0f}</b> DPS · pen <b>{pen}</b> · {SHELL[shell]}'

def gun_box(tank, slot):
    key, kind, status, model, cls, note = slot
    g = GUNS[key]
    ammo = ""
    for name, pen, dmg, shell, st in g["ammo"]:
        xp, gold = cost(tank, AMMO_COST)
        ammo += (f'<div class="ammo"><span class="aname">+ {E(name)}</span> pen <b>{pen}</b> · {dmg} dmg · {SHELL[shell]}'
                 f' <span class="acost">{xp} XP + {gold} gold</span>'
                 + ('<span class="chip s-proto">prototype</span>' if st == "proto" else "") + '</div>')
    return (f'<div class="box gun k-{kind}"><div class="slot">{SLOT[kind]}</div><div class="bname">{E(g["name"])}</div>'
            f'<div class="stat">{gun_stats(tank, g)}</div>{ammo}{cost_html(tank, cls)}<div class="chips">{chip(status, model)}</div>'
            + (f'<div class="note">{E(note)}</div>' if note else "") + '</div>')

def tree_cost(tank):
    xp = gold = 0
    for st in tank["hull"]:
        if st[6]: a, b = cost(tank, st[6]); xp += a; gold += b
    for sl in tank["guns"]:
        if sl[4]: a, b = cost(tank, sl[4]); xp += a; gold += b
        for _ in GUNS[sl[0]]["ammo"]: a, b = cost(tank, AMMO_COST); xp += a; gold += b
    return xp, gold

def tank_card(t):
    arrow = '<div class="arrow">→</div>'
    hull = arrow.join(hull_box(t, i, s) for i, s in enumerate(t["hull"]))
    line = [s for s in t["guns"] if s[1] in ("stock", "main")]; side = [s for s in t["guns"] if s[1] == "side"]
    guns = arrow.join(gun_box(t, s) for s in line)
    if side: guns += '<div class="arrow or">or</div>' + '<div class="arrow or">or</div>'.join(gun_box(t, s) for s in side)
    xp, gold = tree_cost(t)
    price = f'{t["price"]} gold' if t["price"] else "free starter"
    sell = (f' · sells for {int(t["price"] * SELL_FRAC)} fresh, {int((t["price"] + gold) * SELL_FRAC)} fully upgraded' if t["price"] else "")
    return (f'<div class="tank"><h3>{E(t["name"])} <span class="meta">{ROLE[t["role"]]} · {price} · ricochet {RICOCHET[t["role"]]} % · roof {t["roof"]} mm</span></h3>'
            f'<div class="row"><div class="lbl">Hull<br><span>front / side / rear</span></div><div class="steps">{hull}</div></div>'
            f'<div class="row"><div class="lbl">Guns</div><div class="steps">{guns}</div></div>'
            f'<div class="foot">Whole tree: <b>{xp} XP</b> and <b>{gold} gold</b> in fees{sell}. Front today: {t["today_front"]} mm.</div></div>')

def cell(a, b, sa, sb, ga, gb, ammo):
    x = best(a, b, sb, ga, ammo)[1]; y = best(b, a, sa, gb, ammo)[1]
    ratio = y[1] / x[1] if x[1] > 0 else 9
    far = max(ratio, 1 / ratio)
    cls = "ok" if far <= 1.25 else ("mid" if far <= 1.6 else "bad")
    win = a["name"] if ratio > 1.03 else (b["name"] if ratio < 0.97 else "even")
    return f'<td class="{cls}"><b>{x[1]:.0f} s</b> vs {y[1]:.0f} s<br><span>{E(win)}</span></td>'

def matrix(tier, fresh):
    G = [t for t in TANKS if t["tier"] == tier and t["side"] == "Germany"]; A = [t for t in TANKS if t["tier"] == tier and t["side"] == "Allies"]
    out = '<table class="mx"><tr><th></th>' + "".join(f'<th>{E(a["name"])}</th>' for a in A) + '</tr>'
    for g in G:
        out += f'<tr><th>{E(g["name"])}</th>'
        for a in A:
            out += cell(g, a, 0, 0, ("stock",), ("stock",), False) if fresh else cell(g, a, 2, 2, ALL, ALL, True)
        out += '</tr>'
    return out + '</table>'

CROSS = [("stuart", "pz3"), ("pz2", "crusader"), ("pz3", "m4_75"), ("crusader", "pz4g"), ("stug3", "m4_75"), ("matilda2", "pz4g"),
         ("pz4g", "comet"), ("m4_75", "panther"), ("jagdpanzer_iv", "pershing"), ("m10", "jagdpanther"), ("churchill", "tiger1"), ("brummbaer", "pershing")]

def cross_table():
    out = '<table class="mx"><tr><th>Fully upgraded (lower tier)</th><th>Fresh (next tier)</th><th>Time to kill each other</th></tr>'
    for lo, hi in CROSS:
        a, b = by[lo], by[hi]
        out += f'<tr><th>{E(a["name"])}</th><th>{E(b["name"])}</th>{cell(a, b, 2, 0, ALL, ("stock",), True)}</tr>'
    return out + '</table>'

def gun_table():
    out = ('<table><tr><th>Gun</th><th>Shell</th><th colspan="4">Today</th><th colspan="4">Proposed</th><th>Unlockable ammunition</th></tr>'
           '<tr class="sub"><th></th><th></th><th>dmg</th><th>reload</th><th>DPS</th><th>pen</th><th>dmg</th><th>reload</th><th>DPS</th><th>pen</th><th></th></tr>')
    for k, g in GUNS.items():
        if k == "kwk38_20l": continue
        if g["today"]:
            td, tr, tp, ts = g["today"]; tdps = dps(dict(g, dmg=td, reload=tr))
            today = f'<td>{td}</td><td>{tr}</td><td>{tdps:.0f}</td><td>{tp}{" (" + SHELL[ts] + ")" if ts != g["shell"] else ""}</td>'
        else: today = '<td colspan="4" class="dim">not in the game</td>'
        def ch(new, old): return ' class="chg"' if g["today"] and new != old else ""
        t = g["today"] or (None, None, None, None)
        ammo = "; ".join(f'{E(n)}: pen {p}, {d} dmg' for n, p, d, s, st in g["ammo"]) or "–"
        out += (f'<tr><th>{E(g["name"])}</th><td>{SHELL[g["shell"]]}</td>{today}<td{ch(g["dmg"], t[0])}>{g["dmg"]}</td><td{ch(g["reload"], t[1])}>{g["reload"]}</td>'
                f'<td>{dps(g):.0f}</td><td{ch(g["pen"], t[2])}>{g["pen"]}</td><td class="l">{ammo}</td></tr>')
    return out + '</table>'

def ric_table():
    out = '<table><tr><th>Target</th><th>Its chance</th><th>Your pen = its armour</th><th>Pen 1.25×</th><th>Pen 1.5×</th><th>Pen 2× or more</th><th>With Brace (+25)</th></tr>'
    for role, base in [("Heavy", 20), ("Casemate tank destroyer", 15), ("Medium", 10), ("Light, turreted tank destroyer", 5)]:
        out += (f'<tr><th>{role}</th><td>{base} %</td><td>{base} %</td><td>{base / 1.25:.0f} %</td><td>{base / 1.5:.0f} %</td><td>{base / 2:.1f} %</td>'
                f'<td>{(base + 25) if role == "Heavy" else "–"}{" %" if role == "Heavy" else ""}</td></tr>')
    return out + '</table>'

CSS = """
:root{--bg:#14171a;--card:#1d2226;--box:#262d33;--line:#3a444d;--tx:#e6e9ec;--dim:#98a3ad;--acc:#e0b050;--ger:#b9bfc6;--all:#8fb573}
*{box-sizing:border-box}body{background:var(--bg);color:var(--tx);font:15px/1.45 system-ui,Segoe UI,Roboto,sans-serif;margin:0;padding:24px 32px 80px}
h1{font-size:28px;margin:0 0 4px}h2{font-size:22px;margin:44px 0 10px;padding-top:14px;border-top:2px solid var(--line)}h3{font-size:18px;margin:0 0 8px}
h4{margin:18px 0 6px;font-size:16px;color:var(--acc)}p,li{max-width:1100px}.dim{color:var(--dim)}
nav a{color:var(--acc);margin-right:16px;text-decoration:none}nav{margin:10px 0 0}
table{border-collapse:collapse;margin:8px 0 14px}th,td{border:1px solid var(--line);padding:5px 10px;text-align:center;vertical-align:top}
th{background:#222930;font-weight:600;text-align:left}td.l{text-align:left}tr.sub th{font-weight:400;color:var(--dim);text-align:center}
td.chg{color:var(--acc);font-weight:700}
.cols{display:grid;grid-template-columns:repeat(auto-fit,minmax(820px,1fr));gap:22px}.side h3.sideh{font-size:20px;margin:6px 0 10px}
.side.g h3.sideh{color:var(--ger)}.side.a h3.sideh{color:var(--all)}
.tank{background:var(--card);border:1px solid var(--line);border-radius:8px;padding:12px 14px;margin:0 0 16px}
.tank .meta{font-size:13px;font-weight:400;color:var(--dim);margin-left:8px}
.row{display:flex;gap:10px;margin:8px 0;align-items:stretch}.lbl{width:64px;flex:none;font-weight:700;color:var(--acc);padding-top:6px}
.lbl span{font-weight:400;font-size:11px;color:var(--dim)}
.steps{display:flex;flex-wrap:wrap;gap:6px;align-items:stretch}.arrow{align-self:center;color:var(--dim);font-size:20px}.arrow.or{font-size:13px;font-style:italic}
.box{background:var(--box);border:1px solid var(--line);border-radius:6px;padding:7px 9px;width:232px;font-size:13px}
.box.gun{width:262px}.box.k-side{border-style:dashed}.bname{font-weight:700;font-size:14px}.slot{font-size:11px;text-transform:uppercase;letter-spacing:.05em;color:var(--dim)}
.stat{margin-top:2px}.cost{margin-top:5px;color:var(--acc);font-weight:600}.cost.free{color:var(--dim);font-weight:400}
.ammo{margin-top:4px;padding-top:4px;border-top:1px dotted var(--line)}.aname{font-weight:600}.acost{color:var(--acc);white-space:nowrap}
.note{color:var(--dim);font-size:12px;margin-top:4px}.chips{margin-top:5px}
.chip{display:inline-block;font-size:11px;border-radius:9px;padding:0 7px;margin-right:4px;border:1px solid}
.s-real{color:#8a959e;border-color:#56616a}.s-proto{color:#e0b050;border-color:#8a6c2c}.s-field{color:#6fb1d6;border-color:#3b6e8a}
.s-inv{color:#e57b6a;border-color:#8f4034}.m-new{color:#c79be6;border-color:#74528c}
.foot{font-size:13px;color:var(--dim);margin-top:6px}
table.mx td{min-width:150px}table.mx td span{font-size:12px;color:var(--dim)}td.ok{background:#1f3327}td.mid{background:#3a3320}td.bad{background:#40242a}
.key span{margin-right:14px}.grid2{display:grid;grid-template-columns:repeat(auto-fit,minmax(560px,1fr));gap:8px 28px}
"""

def trees():
    out = ""
    for tier in range(4):
        out += f'<h2 id="t{tier}">Tier {tier} tech trees</h2><div class="cols">'
        for side, cls in (("Germany", "g"), ("Allies", "a")):
            out += f'<div class="side {cls}"><h3 class="sideh">{side}</h3>' + "".join(tank_card(t) for t in TANKS if t["tier"] == tier and t["side"] == side) + '</div>'
        out += '</div>'
    return out

def matrices():
    out = ""
    for tier in range(4):
        out += f'<h4>Tier {tier}</h4><div class="grid2"><div><div class="dim">Fresh vs fresh (starting hull, starting gun, standard ammunition)</div>{matrix(tier, True)}</div>'
        out += f'<div><div class="dim">Fully upgraded vs fully upgraded (best gun and ammunition for the job)</div>{matrix(tier, False)}</div></div>'
    return out

n_new = sum(1 for t in TANKS for s in t["hull"] if s[5] == "new") + sum(1 for t in TANKS for s in t["guns"] if s[3] == "new")
n_inv = sum(1 for t in TANKS for s in t["hull"] if s[4] == "inv") + sum(1 for t in TANKS for s in t["guns"] if s[2] == "inv")

PAGE = f"""<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Panzer Lanes: progression overhaul, stats and tech trees</title>
<style>{CSS}</style></head><body>
<h1>Panzer Lanes: progression overhaul</h1>
<div class="dim">Stats and tech trees, draft 2 (2026-12-03). Nothing here is in the game yet. <b>Every number is a first guess that can and WILL change in balancing.</b> Spec: design/specs/progression_overhaul.md</div>
<nav><a href="#rules">Rules</a><a href="#targets">Tier targets</a><a href="#t0">Tier 0</a><a href="#t1">Tier 1</a><a href="#t2">Tier 2</a><a href="#t3">Tier 3</a>
<a href="#guns">Guns</a><a href="#check">Duel check</a><a href="#items">Items</a><a href="#economy">Economy</a><a href="#abilities">Abilities</a><a href="#open">Open points</a></nav>

<h2 id="rules">The rules in short</h2>
<div class="grid2">
<div><h4>Three layers</h4><ul>
<li><b>Tier, bought with gold.</b> No tier timers. Any tank of any tier, as soon as you can pay for it.</li>
<li><b>Tank upgrades, unlocked with XP earned in that tank</b>, then fitted for a small gold fee. Hull steps, guns, ammunition. Owned guns and ammunition are swapped at the HQ for free.</li>
<li><b>Items, bought with gold.</b> They stay with you when you change tanks.</li>
<li><b>Selling a tank</b> returns {int(SELL_FRAC * 100)} % of its price and of the fees paid on it. Its XP is lost.</li></ul></div>
<div><h4>What counts as an upgrade</h4><ul>
<li>A gun step changes the calibre, the shell type or the way the gun is used. No "same gun, 5 mm more penetration" steps.</li>
<li>A fresh tank arrives with its early hull and, where history has one, the previous tier's gun. A fully upgraded tank is roughly a match for a fresh tank of the next tier.</li>
<li>Each hull step raises armour and the HP pool (90 % / 100 % / 110 % of the tank's HP).</li>
<li>Special ammunition trades damage for penetration, so it is a choice and not a pure improvement.</li></ul></div>
<div><h4>Damage and reload</h4><ul>
<li>Damage per shot follows the gun's power (square root of shot energy; Sherman 75 mm = 100). A long 7.5 cm hits harder than a short one.</li>
<li>Reload is set so a tier's own guns reach that tier's DPS: {" / ".join(str(v) for v in DPS_BAND.values())} for tiers 0-3.</li>
<li>The tank changes the reload too: heavies load 15 % slower, lights 10 % slower, turreted tank destroyers 10 % faster.</li>
<li>The short 7.5 cm fires a plain shell by default (low penetration, never bounces, always does at least 30 %). HEAT is its unlock.</li></ul></div>
<div><h4>Upgrade costs</h4>
<table><tr><th>Step size</th><th>XP (tier 0 / 1 / 2 / 3)</th><th>Gold fee</th></tr>
{"".join(f'<tr><th>{k}</th><td>{" / ".join(str(int(round(v[0] * XP_TIER_MULT[t] / 5.0)) * 5) for t in range(4))}</td><td>{int(v[1] * 100)} % of the tank price</td></tr>' for k, v in COST.items())}
</table><div class="dim">Today a seat earns about 25 XP per minute at tiers 0-2 and about 55 at tier 3, and keeps a tank 4-8 minutes. Ammunition is a "small" step.</div></div>
</div>
<h4>Ricochet chance</h4>
<p>Every tank has a flat chance to bounce a shell that hits its front (the front plate, or a glancing hit on an angled side, the same cases that already get the front damage reduction). A bounce does no damage. HE never bounces.
<b>Overmatch:</b> the chance is multiplied by armour ÷ penetration, never above the tank's own chance and never below half of it. Rule of thumb: twice the penetration, half the bounces; a tank never drops below half its chance. The aim readout shows the final number.</p>
{ric_table()}
<p class="dim">Items: Deflector plates raise your own chance (cap 45 % in total); Better gunsight optics lower the chance of the tanks you shoot, but never below half of their chance. Brace (heavy Q) adds 25 points for 4 seconds.</p>
<div class="key"><b>Tags in the trees:</b> <span class="chip s-real">real</span> series production <span class="chip s-proto">prototype</span> prototype, pilot or documented proposal
<span class="chip s-field">field mod</span> field modification <span class="chip s-inv">invented</span> made up for the game ({n_inv} steps)
<span class="chip m-new">new model part</span> needs modelling work ({n_new} parts); everything else is data only or uses parts we have.</div>

<h2 id="targets">Tier targets</h2>
<table><tr><th>Tier</th><th>HP (medium)</th><th>DPS of the tier's own guns</th><th>Front, light</th><th>Front, medium</th><th>Front, tank destroyer</th><th>Front, heavy</th><th>Pen, starting gun</th><th>Pen, own gun</th><th>Pen, special ammunition</th><th>Tank price</th></tr>
<tr><th>0</th><td>400</td><td>22</td><td>25 → 45</td><td>–</td><td>–</td><td>–</td><td>38-42</td><td>38-42</td><td>52-58</td><td>free</td></tr>
<tr><th>1</th><td>500</td><td>27</td><td>–</td><td>35 → 65</td><td>50 → 85</td><td>55 → 85</td><td>42-55</td><td>70-75</td><td>90-120</td><td>800-1000</td></tr>
<tr><th>2</th><td>600</td><td>34</td><td>30 → 50</td><td>55 → 91</td><td>66 → 95</td><td>100 → 125 (Churchill VII 152)</td><td>55-80</td><td>105-110</td><td>130-150</td><td>1300-1800</td></tr>
<tr><th>3</th><td>750</td><td>43</td><td>–</td><td>75 → 139</td><td>66 → 139 (165)</td><td>109 → 160</td><td>110-150</td><td>135-200</td><td>168-195</td><td>2800-3400</td></tr></table>
<p class="dim">Front values are effective millimetres, slope included: start hull → fully upgraded hull.</p>

{trees()}

<h2 id="guns">Guns: today and proposed</h2>
<p class="dim">Base values of the gun; the tank's reload share comes on top. Changed values are highlighted. Penetration is one flat number per shell, as today.</p>
{gun_table()}

<h2 id="check">Duel check</h2>
<p>Calculated, not simulated: both tanks square-on, every shot hits the front, ricochet chance averaged in. Each cell is the time the German tank needs to kill, then the time the Allied tank needs; the name is who wins.
Green: within 25 %. Yellow: within 60 %. Red: more. Today's batches show that this kind of table predicts the bot duels almost exactly.</p>
<p class="dim">Read it with care: heavies and tank destroyers are meant to win head-on against mediums and lights, which win by flanking. Howitzers look worse here than they play, because roof hits from arcing shells are not counted.</p>
{matrices()}
<h4>Fully upgraded tank against a fresh tank of the next tier</h4>
<p class="dim">The goal is "about even". First time is the lower-tier tank's time to kill.</p>
{cross_table()}

<h2 id="items">Items</h2>
<p>{ITEM_SLOTS} shared slots, also used by repair kits and binoculars. Flat items suit weak tanks, percent items strong ones. Two components plus a recipe ({ITEM_RECIPE_PRICE} gold) make a combined item with a small extra; a combined item can be upgraded once more ({ITEM_LEVEL2_PRICE} gold, about {ITEM_LEVEL2_MULT}x the bonuses). Turret traverse appears in one combined item only.</p>
<div class="grid2"><div><table><tr><th>Component ({ITEM_COMPONENT_PRICE} gold)</th><th>Stat</th><th>Gives</th></tr>
{"".join(f'<tr><th>{E(n)}</th><td class="l">{E(st)}</td><td class="l">{E(v)}</td></tr>' for i, n, st, v in ITEM_COMPONENTS)}
</table><table><tr><th>Stat</th><th>Cap from all items</th></tr>{"".join(f'<tr><th>{E(a)}</th><td class="l">{E(b)}</td></tr>' for a, b in ITEM_CAPS)}</table></div>
<div><table><tr><th>Combined item</th><th>From</th><th>Gives</th></tr>
{"".join(f'<tr><th>{E(n)}</th><td class="l">{E(f)}</td><td class="l">{E(g)}</td></tr>' for i, n, f, g in ITEM_RECIPES)}
</table></div></div>

<h2 id="economy">Economy</h2>
<div class="grid2"><div><h4>Income: farm for it</h4>
<table><tr><th>Source, per seat over 20 minutes</th><th>Today (measured)</th><th>Proposed</th><th>How</th></tr>
{"".join(f'<tr><th>{E(a)}</th><td>{b}</td><td>{c}</td><td class="l">{E(d)}</td></tr>' for a, b, c, d in INCOME)}
</table></div>
<div><h4>Pacing targets</h4><ul>
<li>Tier 1 at about minute 3-4, tier 2 at 8-9, tier 3 at 13-15 for an average player who trades in the old tank. Prices get set from a gold-curve batch.</li>
<li>Tank prices as first guesses: tier 1 800-1000, tier 2 1300-1800, tier 3 2600-3400. German tier 3 tanks cost a little more.</li>
<li>Fees for a whole tree come to roughly half the tank's price. The Churchill VII hull and the Jagdpanther's 1943 hull are priced as a deliberate big investment.</li>
<li>Today a seat sits on about 2200 unspent gold at minute 20. Fees and items are there to use it.</li></ul></div></div>

<h2 id="abilities">Abilities</h2>
<table><tr><th>Role</th><th>Q (defensive)</th><th>E</th></tr>
<tr><th>Light</th><td class="l">Sprint (as today)</td><td class="l">open; later a call-in chosen at the HQ</td></tr>
<tr><th>Medium</th><td class="l">Smoke screen (as today)</td><td class="l">open; candidate: crippling shots (vision port, track, turret, engine)</td></tr>
<tr><th>Heavy</th><td class="l">Brace: +25 ricochet points for 4 s (today: partial hits −25 %)</td><td class="l">open</td></tr>
<tr><th>Tank destroyer</th><td class="l">Ambush (as today)</td><td class="l">open; candidate: a shot that cannot bounce</td></tr></table>

<h2 id="open">Known weak spots of this draft</h2><ul>
<li><b>A fresh medium on its starter gun barely hurts a heavy's front</b> (Pz III against the Matilda, Pz IV against the Churchill). Its first gun step is cheap on purpose.</li>
<li><b>The next tier is now clearly stronger</b> (DPS +25 % per tier): a fully upgraded tank against a fresh one of the next tier mostly loses (0.7-0.8 of its speed). Balance target 0.8-1.0.</li>
<li><b>The Luchs</b> still loses most head-on fights at tier 2. It is a scout; whether that is enough is a play question.</li>
<li><b>Howitzers</b> (Brummbär, StuH, 105, 95) cannot be judged from the table: roof hits from arcing shells are not counted. They need simulated batches.</li>
<li><b>{n_new} new model parts</b> (barrels, a few hulls, roof kits). Until they exist the nearest existing part stands in.</li></ul>
</body></html>"""

def md_tables():
    out = ["<!-- generated:start (design/proposals/tools/progression_draft.py; edit the data file, then rerun) -->", ""]
    out.append("**Every number below is a first guess that can and WILL change in balancing.**")
    out.append("")
    out.append("#### Guns")
    out.append("")
    out.append("Base values; the tank's reload share comes on top (light x1.1, heavy x1.15, turreted TD x0.9). Reload = damage / DPS band of the gun's tier (howitzers 0.85 of the band, short 75 0.95). Today's values in brackets.")
    out.append("")
    out.append("| Gun | Shell | Damage | Reload s | DPS | Pen | Magazine | Unlockable ammunition (pen / damage) |")
    out.append("|---|---|---|---|---|---|---|---|")
    for k, g in GUNS.items():
        t = g["today"]
        def br(new, i, fmt="{}"):
            return fmt.format(new) + (f" ({t[i]})" if t and t[i] != new else "")
        mag = f'{g["mag"][0]} x {g["mag"][1]} s' if g.get("mag") else ""
        ammo = "; ".join(f"{n}: {p} / {d}" + (" (prototype)" if st == "proto" else "") for n, p, d, sh, st in g["ammo"]) or ""
        shell = SHELL[g["shell"]] + (f" ({SHELL[t[3]]})" if t and t[3] != g["shell"] else "")
        out.append(f'| {g["name"]} `{k}` | {shell} | {br(g["dmg"], 0)} | {br(g["reload"], 1)} | {dps(g):.0f} | {br(g["pen"], 2)} | {mag} | {ammo} |')
    out.append("")
    for tier in range(4):
        out.append(f"#### Tier {tier} tanks")
        out.append("")
        for t in [x for x in TANKS if x["tier"] == tier]:
            xp, gold = tree_cost(t)
            price = f'{t["price"]} gold' if t["price"] else "free starter"
            out.append(f'**{t["name"]}** `{t["id"]}` ({t["side"]}, {ROLE[t["role"]]}, {price}, ricochet {RICOCHET[t["role"]]} %, roof {t["roof"]} mm; whole tree {xp} XP + {gold} gold)')
            out.append("")
            out.append("| Step | Front / side / rear mm (effective) | HP | Cost (XP + gold) | Tag | Note |")
            out.append("|---|---|---|---|---|---|")
            for i, (name, f, sd, r, st, model, cls, note) in enumerate(t["hull"]):
                c = "included" if cls is None else "{} + {}".format(*cost(t, cls))
                tag = STATUS[st][0] + (", new model part" if model == "new" else "")
                out.append(f"| Hull {i + 1}: {name} | {f} / {sd} / {r} | {hp_at(t, i)} | {c} | {tag} | {note} |")
            for key, kind, st, model, cls, note in t["guns"]:
                g = GUNS[key]; c = "included" if cls is None else "{} + {}".format(*cost(t, cls))
                tag = STATUS[st][0] + (", new model part" if model == "new" else "")
                rl = reload_of(t, g)
                out.append(f'| Gun ({SLOT[kind]}): {g["name"]} | dmg {g["dmg"]}, reload {rl:.1f} s, pen {g["pen"]}, {SHELL[g["shell"]]} | | {c} | {tag} | {note} |')
                for n, p, d, sh, st2 in g["ammo"]:
                    out.append(f'| Ammo for the {g["name"]}: {n} | pen {p}, dmg {d}, {SHELL[sh]} | | ' + "{} + {}".format(*cost(t, AMMO_COST)) + f' | {STATUS[st2][0]} | |')
            out.append("")
    out.append("#### Calculated duel check (square-on, every shot hits the front, ricochet averaged in)")
    out.append("")
    out.append("Cell = German time to kill / Allied time to kill in seconds, fresh vs fresh | fully upgraded vs fully upgraded.")
    out.append("")
    for tier in range(4):
        G = [t for t in TANKS if t["tier"] == tier and t["side"] == "Germany"]; A = [t for t in TANKS if t["tier"] == tier and t["side"] == "Allies"]
        out.append("| Tier %d | %s |" % (tier, " | ".join(a["name"] for a in A)))
        out.append("|---|" + "---|" * len(A))
        for g in G:
            cells = []
            for a in A:
                f1 = best(g, a, 0, ("stock",), False)[1][1]; f2 = best(a, g, 0, ("stock",), False)[1][1]
                u1 = best(g, a, 2, ALL, True)[1][1]; u2 = best(a, g, 2, ALL, True)[1][1]
                cells.append(f"{f1:.0f} / {f2:.0f} \\| {u1:.0f} / {u2:.0f}")
            out.append(f'| {g["name"]} | ' + " | ".join(cells) + " |")
        out.append("")
    out.append("Fully upgraded lower tier vs fresh next tier (time to kill, lower tier first):")
    out.append("")
    out.append("| Lower tier, fully upgraded | Next tier, fresh | Seconds |")
    out.append("|---|---|---|")
    for lo, hi in CROSS:
        a, b = by[lo], by[hi]
        x = best(a, b, 0, ALL, True)[1][1]; y = best(b, a, 2, ("stock",), True)[1][1]
        out.append(f'| {a["name"]} | {b["name"]} | {x:.0f} / {y:.0f} |')
    out += ["", "<!-- generated:end -->"]
    return "\n".join(out)


review = os.path.join(ROOT, "review", "progression_overhaul_2026-12-03")
os.makedirs(review, exist_ok=True)
open(os.path.join(review, "01_techtree.html"), "w").write(PAGE)
spec = os.path.join(ROOT, "design", "specs", "progression_overhaul.md")
if os.path.exists(spec):
    text = open(spec).read()
    new = re.sub(r"<!-- generated:start.*?<!-- generated:end -->", lambda m: md_tables(), text, flags=re.S)
    open(spec, "w").write(new)
print("written", review, "and the spec tables;", n_new, "new parts,", n_inv, "invented")
