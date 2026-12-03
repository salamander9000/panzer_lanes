# Draft numbers of the progression overhaul (design/specs/progression_overhaul.md). First guesses that can and WILL change in balancing; nothing in the game reads this file.
# Status tags: real = series production, proto = prototype / pilot / documented proposal, field = field modification, inv = invented.
# model: "have" = a model part exists today, "new" = needs a new model part, "data" = no visible change needed.

RICOCHET = {"light": 5, "td": 5, "medium": 10, "td_casemate": 15, "heavy": 20}
DPS_BAND = {0: 22, 1: 27, 2: 34, 3: 43}   # +25 % per tier (draft 1 had 22 / 26 / 31 / 37)
XP_TIER_MULT = {0: 0.6, 1: 1.0, 2: 1.3, 3: 2.0}
COST = {  # class -> (base XP, gold fee as share of the tank price)
    "small": (25, 0.08), "medium": (45, 0.12), "large": (70, 0.15), "special": (130, 0.40)}
T0_FEE_BASE = 600
HP_STEP = (0.9, 1.0, 1.1)        # hull steps also change the HP pool (share of the tank's nominal HP)
RELOAD_ROLE = {"light": 1.1, "medium": 1.0, "heavy": 1.15, "td": 0.9, "td_casemate": 1.0}  # the tank's share of the gun's reload
AMMO_COST = "small"
SELL_FRAC = 0.6  # tier 0 tanks are free, so their gold fees use this as the "price"

# gun: dmg, pen, shell (ap / he / heat), gt = the tier whose DPS band the gun is built to, bm = band multiplier (howitzers and the
# short 75 sit a little below the band), mag = (rounds, interval_s). The reload is DERIVED: reload = dmg / (band x bm), for a
# magazine gun the clip cycle hits the band. today = (dmg, reload, pen, shell) or None.
# ammo: unlockable alternative rounds, chosen at the HQ: (name, pen, dmg, shell, status)
GUNS = {
 "kwk38_20":  dict(name="2 cm KwK 38 autocannon", dmg=18, pen=38, shell="ap", gt=0, mag=(10, 0.25), today=(18, 5.5, 35, "ap"),
                   ammo=[("Tungsten-core rounds", 52, 16, "ap", "real")]),
 "kwk38_20l": dict(name="2 cm KwK 38 (Luchs, tungsten rounds)", dmg=16, pen=52, shell="ap", gt=1, mag=(10, 0.25), today=(18, 5.5, 35, "ap"),
                   ammo=[]),
 "flak43_37": dict(name="3.7 cm FlaK 43 L/89", dmg=40, pen=55, shell="ap", gt=2, mag=(8, 0.25), today=None,
                   ammo=[("Tungsten-core rounds", 72, 36, "ap", "real")]),
 "kwk36_37":  dict(name="3.7 cm KwK 36", dmg=45, pen=42, shell="ap", gt=0, today=(58, 3.0, 36, "ap"),
                   ammo=[("Tungsten-core shot", 58, 40, "ap", "real")]),
 "m6_37":     dict(name="37 mm M6", dmg=52, pen=40, shell="ap", gt=0, today=(55, 2.5, 64, "ap"),
                   ammo=[("Capped AP (M51)", 54, 50, "ap", "real")]),
 "m2_twin50": dict(name="Twin .50 MG", dmg=11, pen=24, shell="ap", gt=0, mag=(14, 0.13), today=(11, 4.5, 22, "ap"), ammo=[]),
 "qf2":       dict(name="2-pounder", dmg=52, pen=45, shell="ap", gt=0, today=(60, 2.8, 58, "ap"),
                   ammo=[("High-velocity shot", 62, 48, "ap", "real")]),
 "kwk39_50":  dict(name="5 cm KwK 39 (long)", dmg=75, pen=70, shell="ap", gt=1, today=(78, 3.0, 74, "ap"),
                   ammo=[("Tungsten-core shot", 95, 65, "ap", "real")]),
 "qf6":       dict(name="6-pounder", dmg=90, pen=75, shell="ap", gt=1, today=(85, 3.6, 100, "ap"),
                   ammo=[("Discarding sabot", 120, 75, "ap", "real")]),
 "kwk37_75":  dict(name="Short 7.5 cm (L/24)", dmg=110, pen=55, shell="he", gt=1, bm=0.95, today=(120, 5.0, 100, "heat"),
                   ammo=[("HEAT (hollow charge)", 90, 95, "heat", "real")]),
 "qf3in_how": dict(name="3-inch howitzer", dmg=140, pen=40, shell="he", gt=1, bm=0.85, today=(140, 5.0, 40, "he"), ammo=[]),
 "stuh42":    dict(name="10.5 cm StuH 42", dmg=200, pen=50, shell="he", gt=2, bm=0.85, today=(200, 7.0, 50, "he"),
                   ammo=[("HEAT", 100, 150, "heat", "real")]),
 "kwk40_75":  dict(name="Long 7.5 cm (L/48)", dmg=120, pen=105, shell="ap", gt=2, today=(100, 3.8, 117, "ap"),
                   ammo=[("Tungsten-core shot", 130, 105, "ap", "real")]),
 "m3_75":     dict(name="75 mm M3", dmg=100, pen=80, shell="ap", gt=2, today=(100, 3.5, 88, "ap"),
                   ammo=[("HVAP T45", 112, 90, "ap", "proto")]),
 "qf75":      dict(name="QF 75 mm", dmg=100, pen=80, shell="ap", gt=2, today=(100, 3.8, 88, "ap"), ammo=[]),
 "m1a1_76":   dict(name="76 mm M1A1", dmg=140, pen=108, shell="ap", gt=2, today=(100, 4.0, 108, "ap"),
                   ammo=[("HVAP M93", 135, 125, "ap", "real")]),
 "m7_3in":    dict(name="3-inch M7", dmg=140, pen=108, shell="ap", gt=2, today=(100, 4.0, 108, "ap"),
                   ammo=[("HVAP M93", 135, 125, "ap", "real")]),
 "qf17":      dict(name="17-pounder", dmg=115, pen=150, shell="ap", gt=2, today=None,
                   ammo=[("Discarding sabot", 185, 100, "ap", "real")]),
 "how105":    dict(name="105 mm howitzer", dmg=200, pen=50, shell="he", gt=2, bm=0.85, today=(200, 7.0, 50, "he"),
                   ammo=[("HEAT", 100, 150, "heat", "real")]),
 "qf95_how":  dict(name="95 mm howitzer", dmg=180, pen=45, shell="he", gt=2, bm=0.85, today=(180, 6.5, 45, "he"),
                   ammo=[("HEAT", 105, 135, "heat", "real")]),
 "stuh43":    dict(name="15 cm StuH 43", dmg=280, pen=50, shell="he", gt=2, bm=0.85, today=(280, 7.0, 60, "he"),
                   ammo=[("HEAT (hollow charge)", 120, 200, "heat", "real")]),
 "kwk42_75":  dict(name="7.5 cm L/70", dmg=150, pen=150, shell="ap", gt=3, today=(100, 4.2, 151, "ap"),
                   ammo=[("Tungsten-core shot", 185, 130, "ap", "real")]),
 "qf77":      dict(name="77 mm HV", dmg=135, pen=140, shell="ap", gt=3, today=(100, 3.8, 143, "ap"),
                   ammo=[("Discarding sabot", 178, 120, "ap", "real")]),
 "kwk36_88":  dict(name="8.8 cm L/56", dmg=160, pen=135, shell="ap", gt=3, today=(160, 6.0, 133, "ap"),
                   ammo=[("Tungsten-core shot", 168, 140, "ap", "real")]),
 "m3_90":     dict(name="90 mm M3", dmg=170, pen=140, shell="ap", gt=3, today=(170, 5.5, 143, "ap"),
                   ammo=[("HVAP", 195, 150, "ap", "real")]),
 "pak43_88":  dict(name="8.8 cm L/71", dmg=200, pen=200, shell="ap", gt=3, today=(160, 6.0, 224, "ap"), ammo=[]),
}

def _derive_reloads():
    for g in GUNS.values():
        band = DPS_BAND[g["gt"]] * g.get("bm", 1.0)
        if g.get("mag"):
            n, iv = g["mag"]; g["reload"] = round(n * g["dmg"] / band - (n - 1) * iv, 1)
        else:
            g["reload"] = round(g["dmg"] / band, 1)
_derive_reloads()

# hull step: (name, front, side, rear, status, model, cost class, note)   front = effective mm incl. slope
# gun slot: (gun key, slot: stock / main / side, status, model, cost class, note)
TANKS = [
 dict(id="pz2", name="Panzer II", side="Germany", tier=0, role="light", price=0, hp=400, roof=10, today_front=36,
  hull=[("Early hull (Ausf. C)", 25, 15, 15, "real", "data", None, "Rounded nose, 15 mm plates; game value above the real plate"),
        ("Bolted 20 mm plates", 35, 15, 15, "real", "data", "small", "The 1940 retrofit; about the same front as the Ausf. F"),
        ("Extra plates on the Ausf. F", 45, 20, 15, "inv", "data", "medium", "Invented, modelled on the 1940 retrofit")],
  guns=[("kwk38_20", "stock", "real", "have", None, "Burst of 10 rounds, then a long reload"),
        ("kwk36_37", "side", "inv", "have", "medium", "Single shots; fictional fit (already in the game)")]),
 dict(id="stuart", name="Stuart", side="Allies", tier=0, role="light", price=0, hp=400, roof=13, today_front=45,
  hull=[("M2A4 hull", 26, 20, 20, "real", "data", None, "1940 light tank, 25 mm plates"),
        ("M3 hull", 36, 25, 25, "real", "data", "small", "38 mm front"),
        ("M5A1 sloped hull", 45, 25, 25, "real", "data", "medium", "The model the game has now")],
  guns=[("m6_37", "stock", "real", "have", None, "Single shots"),
        ("m2_twin50", "side", "inv", "have", "medium", "Long bursts, low penetration: lights, sides, wave units")]),

 dict(id="pz3", name="Panzer III", side="Germany", tier=1, role="medium", price=900, hp=500, roof=12, today_front=62,
  hull=[("Ausf. F hull", 35, 30, 25, "real", "data", None, "30 mm all round"),
        ("Ausf. J hull", 55, 30, 40, "real", "data", "small", "50 mm front"),
        ("Ausf. L, spaced plates + Schürzen", 65, 38, 40, "real", "have", "medium", "50 + 20 spaced; side skirts shown")],
  guns=[("kwk36_37", "stock", "real", "new", None, "The gun the early Pz III really had"),
        ("kwk39_50", "main", "real", "have", "small", "The tank's own gun"),
        ("kwk37_75", "side", "real", "have", "medium", "Ausf. N: slow heavy shell, arcs")]),
 dict(id="stug3", name="StuG III", side="Germany", tier=1, role="td_casemate", price=1000, hp=500, roof=14, today_front=82,
  hull=[("Ausf. B hull", 50, 30, 30, "real", "data", None, "50 mm front"),
        ("Ausf. F/8, bolted 30 mm", 80, 30, 40, "real", "data", "medium", "50 + 30"),
        ("Ausf. G, cast mantlet + Schürzen", 85, 38, 40, "real", "have", "medium", "Side skirts shown")],
  guns=[("kwk37_75", "stock", "real", "have", None, "The 1940 assault gun"),
        ("kwk40_75", "main", "real", "have", "medium", "A tier 2 gun on a tier 1 hull: the StuG's point"),
        ("stuh42", "side", "real", "have", "medium", "Howitzer: high arc, roofs and structures")]),
 dict(id="crusader", name="Crusader", side="Allies", tier=1, role="medium", price=800, hp=500, roof=10, today_front=50,
  hull=[("Mk I hull", 35, 25, 25, "real", "data", None, "30 mm sloped front"),
        ("Mk II hull", 45, 25, 28, "real", "data", "small", "Thicker front plates"),
        ("Mk III + plates round the racks", 50, 30, 28, "real", "data", "small", "Fast, never well armoured")],
  guns=[("qf2", "stock", "real", "new", None, "Mk I / II gun"),
        ("qf6", "main", "real", "have", "small", "Mk III gun"),
        ("qf3in_how", "side", "real", "have", "medium", "Close support howitzer")]),
 dict(id="matilda2", name="Matilda II", side="Allies", tier=1, role="heavy", price=1000, hp=650, roof=20, today_front=76,
  hull=[("Soft-steel pilot hull", 55, 50, 45, "inv", "data", None, "The A12 pilots were mild steel; the lower value is invented"),
        ("Production hull", 78, 65, 55, "real", "data", "medium", "78 mm, every mark"),
        ("Field plates and track links", 85, 65, 55, "field", "data", "small", "Real practice, thickness invented")],
  guns=[("qf2", "stock", "real", "have", None, "Fast, weak"),
        ("qf6", "main", "proto", "new", "medium", "Trial turret with the 6-pounder (built once)"),
        ("qf3in_how", "side", "real", "have", "medium", "Close support howitzer")]),

 dict(id="pz4g", name="Panzer IV", side="Germany", tier=2, role="medium", price=1500, hp=600, roof=12, today_front=81,
  hull=[("Ausf. F hull", 55, 30, 20, "real", "data", None, "50 mm front"),
        ("Ausf. G, bolted 30 mm", 80, 30, 20, "real", "have", "medium", "50 + 30"),
        ("Ausf. H, track links + Schürzen", 88, 38, 20, "real", "have", "medium", "80 mm single plate; skirts shown")],
  guns=[("kwk37_75", "stock", "real", "have", None, "The infantry-support gun of the early Pz IV"),
        ("kwk40_75", "main", "real", "have", "small", "The tank's own gun"),
        ("how105", "side", "inv", "have", "medium", "10.5 cm game fit (already in the game)")]),
 dict(id="m4_75", name="Sherman", side="Allies", tier=2, role="medium", price=1500, hp=600, roof=20, today_front=91,
  hull=[("Early hull, weak hatch hoods", 60, 38, 38, "real", "data", None, "Real plate is 91 effective; the game value stands in for the hood weak spots"),
        ("Appliqué patches", 78, 45, 38, "real", "have", "small", "1943 kits over hoods and ammo racks"),
        ("Late 47° hull", 91, 45, 38, "real", "have", "medium", "No hoods, large hatches")],
  guns=[("m3_75", "stock", "real", "have", None, "Fast general-purpose gun"),
        ("m1a1_76", "main", "real", "have", "medium", "Hits harder, slower; the 17-pounder is the penetration choice"),
        ("how105", "side", "real", "have", "medium", "Howitzer"),
        ("qf17", "side", "real", "new", "large", "Firefly: more penetration, less damage than the 76")]),
 dict(id="jagdpanzer_iv", name="Jagdpanzer IV", side="Germany", tier=2, role="td_casemate", price=1700, hp=600, roof=20, today_front=93,
  hull=[("Early hull, 60 mm", 75, 35, 20, "real", "data", None, "Jan-May 1944"),
        ("Late hull, 80 mm", 95, 35, 20, "real", "data", "medium", "From May 1944"),
        ("Schürzen", 95, 43, 20, "real", "have", "small", "Side skirts")],
  guns=[("kwk40_75", "stock", "real", "have", None, ""),
        ("kwk42_75", "main", "real", "new", "large", "Panzer IV/70: the Panther's gun, 930 built")]),
 dict(id="brummbaer", name="Brummbär", side="Germany", tier=2, role="heavy", price=1800, hp=750, roof=20, today_front=131,
  hull=[("Light nose (later series)", 100, 45, 25, "real", "data", None, ""),
        ("Heavy bolted nose (first series)", 115, 45, 25, "real", "data", "medium", "Costs speed"),
        ("Extra casemate plates", 125, 50, 25, "inv", "data", "medium", "Invented; costs more speed")],
  guns=[("stuh43", "stock", "real", "have", None, "One gun only; an XP step fits the lighter mount (faster reload)")]),
 dict(id="luchs", name="Luchs", side="Germany", tier=2, role="light", price=1300, hp=480, roof=13, today_front=31,
  hull=[("Production hull", 30, 20, 20, "real", "data", None, ""),
        ("20 mm field plates", 40, 20, 20, "field", "have", "small", "4th Panzer Division"),
        ("Leopard-style sloped front", 48, 25, 20, "proto", "data", "medium", "From the cancelled VK 16.02")],
  guns=[("kwk38_20l", "stock", "real", "have", None, "Starts on the tungsten rounds the Pz II has to unlock"),
        ("kwk39_50", "main", "proto", "have", "small", "Planned for vehicle 101 onward: single heavy shots"),
        ("flak43_37", "side", "inv", "new", "small", "Invented fit (the FlaK 43 armed the Ostwind and Möbelwagen): 8-round clips")]),
 dict(id="m24", name="Chaffee", side="Allies", tier=2, role="light", price=1300, hp=480, roof=13, today_front=50,
  hull=[("Lightened hull", 35, 22, 19, "inv", "data", None, "Invented: the real M24 never changed"),
        ("Standard hull", 42, 22, 19, "inv", "data", "small", "Invented middle step"),
        ("Front add-on plates", 50, 25, 19, "inv", "data", "medium", "The real hull's effective value")],
  guns=[("m3_75", "stock", "real", "have", None, "Its only wartime gun; the choice is in the ammunition")]),
 dict(id="m10", name="M10", side="Allies", tier=2, role="td", price=1700, hp=600, roof=8, today_front=70,
  hull=[("Production hull", 66, 22, 22, "real", "data", None, ""),
        ("Plates on the hull bosses", 80, 30, 22, "inv", "data", "medium", "The bosses are real, the plates were never made"),
        ("Turret roof kit", 80, 30, 22, "real", "new", "small", "Roof 8 -> 20 mm against arcing shells")],
  guns=[("m7_3in", "stock", "real", "have", None, ""),
        ("qf17", "main", "real", "new", "large", "Achilles: penetration over damage")]),
 dict(id="churchill", name="Churchill", side="Allies", tier=2, role="heavy", price=1800, hp=800, roof=19, today_front=152,
  hull=[("Mk III hull", 102, 76, 51, "real", "data", None, "102 mm on every mark before the VII"),
        ("Mk X appliqué", 115, 85, 51, "real", "data", "medium", "Thickness of the real plates not found"),
        ("Mk VII hull", 152, 95, 51, "real", "have", "special", "Expensive on purpose; costs speed")],
  guns=[("qf75", "stock", "real", "have", None, ""),
        ("qf6", "side", "real", "new", "medium", "Anti-tank option: sabot rounds out-penetrate the 75"),
        ("qf95_how", "side", "real", "have", "medium", "Close support howitzer")]),

 dict(id="panther", name="Panther", side="Germany", tier=3, role="medium", price=2800, hp=750, roof=16, today_front=139,
  hull=[("Prototype hull (VK 30.02)", 105, 45, 40, "proto", "data", None, "60 mm glacis"),
        ("Ausf. D hull", 139, 45, 40, "real", "data", "medium", "80 mm glacis"),
        ("Ausf. G, thicker sides + Schürzen", 139, 58, 40, "real", "have", "medium", "")],
  guns=[("kwk42_75", "stock", "real", "have", None, ""),
        ("how105", "side", "inv", "new", "medium", "10.5 cm game fit (planned)")]),
 dict(id="comet", name="Comet", side="Allies", tier=3, role="medium", price=2600, hp=750, roof=22, today_front=76,
  hull=[("Cromwell-level front", 75, 30, 30, "real", "data", None, "64-76 mm"),
        ("Comet hull", 90, 32, 30, "real", "data", "small", ""),
        ("Appliqué front", 105, 40, 32, "real", "data", "medium", "As on the up-armoured Cromwells")],
  guns=[("qf77", "stock", "real", "have", None, ""),
        ("qf95_how", "side", "real", "new", "medium", "As on the Cromwell VI")]),
 dict(id="tiger1", name="Tiger I", side="Germany", tier=3, role="heavy", price=3400, hp=950, roof=25, today_front=101,
  hull=[("Pre-series hull, thin sides", 110, 60, 80, "inv", "data", None, "Sides from the VK 36.01; the front value is invented"),
        ("Production hull", 125, 80, 80, "real", "data", "medium", "Game blend of the 100 mm hull and 120 mm mantlet"),
        ("Henschel's bow plate", 140, 80, 80, "proto", "new", "large", "Proposed in 1943, rejected")],
  guns=[("kwk36_88", "stock", "real", "have", None, ""),
        ("kwk42_75", "side", "proto", "new", "medium", "Proposed Rheinmetall turret: more penetration, a little less damage")]),
 dict(id="pershing", name="Pershing", side="Allies", tier=3, role="heavy", price=3200, hp=900, roof=25, today_front=147,
  hull=[("T25 hull", 109, 60, 45, "proto", "data", None, "76 mm sloped, 40 built"),
        ("T26 / M26 hull", 147, 70, 51, "real", "data", "medium", "102 mm sloped"),
        ("Field armour (Super Pershing)", 160, 70, 51, "field", "new", "large", "Welded boiler plates, 1945")],
  guns=[("m1a1_76", "stock", "proto", "new", None, "Ordered for the T25, never fitted"),
        ("m3_90", "main", "real", "have", "small", "The tank's own gun"),
        ("how105", "side", "real", "new", "medium", "M45 close support version")]),
 dict(id="jagdpanther", name="Jagdpanther", side="Germany", tier=3, role="td_casemate", price=3200, hp=800, roof=20, today_front=139,
  hull=[("Hull on the prototype chassis", 105, 45, 40, "inv", "data", None, "Invented: no weaker Jagdpanther existed"),
        ("Production hull", 139, 50, 40, "real", "data", "medium", "80 mm sloped"),
        ("1943 specification hull", 165, 60, 40, "proto", "data", "special", "Paper design, 100 mm sloped; expensive")],
  guns=[("kwk42_75", "stock", "inv", "new", None, "Invented on this hull"),
        ("pak43_88", "main", "real", "have", "medium", "The best gun in tier 3")]),
 dict(id="m36", name="M36", side="Allies", tier=3, role="td", price=3000, hp=750, roof=8, today_front=70,
  hull=[("M10 hull", 66, 22, 22, "real", "data", None, ""),
        ("Sherman hull (M36B1)", 94, 38, 38, "real", "new", "medium", "187 built"),
        ("Turret roof kit", 94, 38, 38, "real", "new", "small", "Roof 8 -> 20 mm against arcing shells")],
  guns=[("m7_3in", "stock", "proto", "new", None, "76 mm class, prototype on this hull"),
        ("m3_90", "main", "real", "have", "small", "The tank's own gun")]),
]

CURVE = [(1.0, 1.0), (0.9, 0.9), (0.8, 0.7), (0.7, 0.4)]
CHIP, HE_MIN, FRONT_MULT = 0.10, 0.30, 1.0

def curve(r):
    if r >= 1: return 1.0
    for (r1, m1), (r0, m0) in zip(CURVE, CURVE[1:]):
        if r >= r0: return m0 + (m1 - m0) * (r - r0) / (r1 - r0)
    return -1.0

def ric_chance(base, armour, pen, shell):
    """Flat chance by class, scaled down by overmatch: base x armour / pen, never above base, never below half."""
    if shell == "he": return 0.0
    return base * min(1.0, max(0.5, armour / pen))

def hit(dmg, pen, shell, armour, ric_base):
    """Expected damage of one hit on the front: (damage if it does not bounce, result word, ricochet chance in %)."""
    r = pen / armour
    m = curve(r)
    if shell == "he": m = max(m, HE_MIN); word = "pen" if r >= 1 else "partial"
    elif r >= 1: word = "pen"
    elif m < 0: m = CHIP; word = "chip"
    else: word = "partial"
    return dmg * m * FRONT_MULT, word, ric_chance(ric_base, armour, pen, shell)

def hp_at(tank, step):
    return int(round(tank["hp"] * HP_STEP[step] / 10.0)) * 10

def reload_of(tank, gun):
    return round(gun["reload"] * RELOAD_ROLE[tank["role"]], 1)

def dps(gun, tank=None):
    rl = reload_of(tank, gun) if tank else gun["reload"]
    if gun.get("mag"):
        n, iv = gun["mag"]; return gun["dmg"] * n / (rl + (n - 1) * iv)
    return gun["dmg"] / rl

def time_for(shots, gun, rl):
    import math
    if gun.get("mag"):
        n, iv = gun["mag"]; clips = math.ceil(shots / n)
        return (clips - 1) * (rl + (n - 1) * iv) + (shots - (clips - 1) * n - 1) * iv
    return (shots - 1) * rl

def duel(att, att_gun, ammo, defender, step):
    """Shots and seconds for att's gun (ammo index or None) to kill defender at hull step (0-based): square-on front, every shot
    hits, the expected ricochet loss included."""
    import math
    g = GUNS[att_gun]
    dmg, pen, shell = g["dmg"], g["pen"], g["shell"]
    if ammo is not None: _, pen, dmg, shell, _ = g["ammo"][ammo]
    d, word, ric = hit(dmg, pen, shell, defender["hull"][step][1], RICOCHET[defender["role"]])
    shots = math.ceil(hp_at(defender, step) / (d * (1 - ric / 100.0)))
    return shots, time_for(shots, g, reload_of(att, g)), word, d, ric

def best(att, defender, step, slots, ammo_ok=True):
    """Fastest kill among the given gun slots of att (default ammo only unless ammo_ok)."""
    out = None
    for key, slot, *_ in att["guns"]:
        if slot not in slots: continue
        for a in [None] + (list(range(len(GUNS[key]["ammo"]))) if ammo_ok else []):
            r = duel(att, key, a, defender, step)
            if out is None or r[1] < out[1][1]: out = ((key, a), r)
    return out

def cost(tank, cls):
    """(XP, gold) of an upgrade of this cost class on this tank."""
    xp, share = COST[cls]
    base = tank["price"] or T0_FEE_BASE
    return int(round(xp * XP_TIER_MULT[tank["tier"]] / 5.0)) * 5, int(round(base * share / 10.0)) * 10

# Items (ADR 0040 + David 2026-12-03). Components: (id, name, stat, flat or percent, value text). Prices are first guesses.
ITEM_COMPONENT_PRICE = 350
ITEM_RECIPE_PRICE = 300
ITEM_LEVEL2_PRICE = 900
ITEM_LEVEL2_MULT = 1.6
ITEM_SLOTS = 6
ITEM_COMPONENTS = [
 ("track_links", "Spare track links", "Armour", "+8 mm on every face"),
 ("extra_plating", "Extra plating", "Armour", "+8 % on every face"),
 ("sandbags", "Sandbags", "HP", "+60 HP"),
 ("reinforced_hull", "Reinforced hull", "HP", "+10 % HP"),
 ("capped_shot", "Capped shot", "Penetration", "+8 mm"),
 ("hardened_cores", "Hardened cores", "Penetration", "+8 %"),
 ("bursting_charge", "Larger bursting charge", "Damage", "+8 per hit"),
 ("hot_loads", "Hot loads", "Damage", "+8 %"),
 ("deflector_plates", "Deflector plates", "Own ricochet chance", "+4 points"),
 ("gunsight_optics", "Better gunsight optics", "Target's ricochet chance against your shots", "-4 points"),
 ("engine_tune", "Engine tune", "Speed", "+6 % top speed and acceleration"),
 ("turret_drive", "Turret drive", "Turret traverse", "+15 %"),
 ("ready_rack", "Ready rack", "Reload", "-6 % reload time"),
]
ITEM_CAPS = [("Armour", "+30 % of the tank's own value"), ("HP", "+30 %"), ("Penetration", "+25 %"), ("Damage", "+25 %"),
             ("Own ricochet chance", "+15 points, 45 % in total"), ("Target's ricochet chance (optics)", "-10 points"),
             ("Speed", "+15 %"), ("Turret traverse", "+40 %"), ("Reload", "-20 %")]
ITEM_RECIPES = [
 ("hardened_steel", "Hardened steel", "Extra plating + Deflector plates", "+10 % armour, +6 ricochet points"),
 ("tank_hunter_rounds", "Tank hunter's rounds", "Hardened cores + Hot loads", "+10 % penetration, +10 % damage, +10 % shell speed"),
 ("assault_kit", "Assault kit", "Sandbags + Spare track links", "+12 % HP, +12 % armour"),
 ("gun_crew_drill", "Gun crew drill", "Ready rack + Better gunsight optics", "-8 % reload, -6 ricochet points on your targets, the gun settles 15 % faster"),
 ("tuned_running_gear", "Tuned running gear", "Engine tune + Turret drive", "+8 % speed, +20 % turret traverse, +10 % hull turn"),
]

# Economy (per seat). Today measured in the 2026-12-03 baseline (3v3 lanes_01, light waves, 20 min, 16 runs).
INCOME = [("Passive", "3900 (57 %)", "1200 (18 %)", "1 gold per second, flat (today 2-4 per second)"),
          ("Depots held", "1190", "1190", "unchanged"),
          ("Wave units near you", "700", "2450", "wave gold x 3.5"),
          ("Kills (bounty)", "515", "1130", "bounty x 2.2"),
          ("Assists", "275", "610", "follows the bounty"),
          ("Total", "6580", "6580", "the same for an average player; about 120 per minute away from the fight")]
