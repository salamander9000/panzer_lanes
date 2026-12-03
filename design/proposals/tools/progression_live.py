"""Loader for the live-data mode of progression_draft.py (`--from-data data --out <dir>`): reads data/ (tank trees, guns,
economy, items) and fills the same structures the draft calculator uses (progression_draft_data.TANKS / GUNS), so the page
renderers and the duel calculator run unchanged on the numbers the game plays. Nothing here is a rule; it only reads files.
Armour: effective mm = plate mm / cos(slope), capped at eff_cap_mult x mm like the sim (sim/combat/armour.gd)."""
import glob, json, math, os, subprocess
import progression_draft_data as D

SIDE = {"germany": "Germany", "allies": "Allies"}
TAG = {"real": "real", "prototype": "proto", "field_mod": "field", "invented": "inv"}   # data tag -> page chip key
SLOT_KIND = {"stock": "stock", "upgrade": "main", "option": "side"}                      # data slot -> draft slot kind

def _read(path):
    with open(path) as f: return json.load(f)

def _num(v):
    return int(v) if float(v) == int(v) else round(float(v), 1)

def git_hash(data_dir):
    """Short hash of HEAD of the repo holding data_dir, plus a flag when data/ has uncommitted changes."""
    try:
        h = subprocess.run(["git", "-C", data_dir, "rev-parse", "--short", "HEAD"], capture_output=True, text=True, check=True).stdout.strip()
        dirty = subprocess.run(["git", "-C", data_dir, "status", "--porcelain", "--", "."], capture_output=True, text=True, check=True).stdout.strip()
        return h + (" + uncommitted changes in data/" if dirty else "")
    except Exception:
        return "unknown (not a git checkout)"

def _round_of(gun, rid):
    """One round of a gun file as a dict (name, pen, dmg, kind, tag) or None when it cannot be fired."""
    r = gun["ammo"].get(rid)
    if r is None or "pen_mm" not in r: return None
    kind = r.get("kind") or (rid if rid in ("ap", "he", "heat") else "ap")
    return dict(id=rid, name=r.get("name") or kind.upper(), pen=_num(r["pen_mm"]), dmg=int(round(gun["damage"] * r.get("damage_mult", 1.0))),
                kind=kind, tag=r.get("tag"), named="name" in r)

def _eff(face, cap):
    slope = math.radians(face.get("slope_deg", 0))
    return int(round(face["mm"] * min(1.0 / math.cos(slope), cap)))

def load(data_dir):
    """Fill D.TANKS / D.GUNS in place (the draft functions read those objects) and return the live-only extras."""
    data_dir = os.path.abspath(data_dir)
    arm = _read(os.path.join(data_dir, "rules", "armour.json"))
    cap = float(arm.get("eff_cap_mult", 4))
    eco = _read(os.path.join(data_dir, "economy.json"))
    items = _read(os.path.join(data_dir, "items.json"))
    abil = _read(os.path.join(data_dir, "abilities.json"))
    gun_files = {}
    for p in sorted(glob.glob(os.path.join(data_dir, "guns", "*.json"))):
        g = _read(p); gun_files[g["id"]] = g
    D.TANKS.clear(); D.GUNS.clear()
    gaps = []
    fitted = {}          # gun id -> tank ids
    offered = {}         # gun id -> round ids offered as unlocks on some tank
    tanks = []
    for p in sorted(glob.glob(os.path.join(data_dir, "tanks", "*", "*.json"))):
        t = _read(p)
        if "hulls" not in t or "price" not in t:
            gaps.append(f'`{t["id"]}`: no upgrade tree (duel reference tank), not on the page'); continue
        role = t["role"]
        if role == "td" and t["turret"].get("casemate"): role = "td_casemate"
        reload_mult = float(t.get("reload_mult", 1.0))
        # hull steps: step 1 is the family's own fields; steps 2+ replace armour / hp, multiply mobility
        hulls = []; hp_steps = []
        for i, h in enumerate(t["hulls"]):
            a = h.get("armour", t["armour"]); hp = h.get("hp", t["hp"])
            hulls.append(dict(id=h["id"], name=h["name"], tag=TAG.get(h.get("tag"), None), note=h.get("note", ""),
                              f=_eff(a["front"], cap), s=_eff(a["side"], cap), r=_eff(a["rear"], cap), roof=_num(a["roof_mm"]), hp=int(hp),
                              speed=float(h.get("mobility", {}).get("speed_mult", 1.0)), xp=h.get("xp"), fee=h.get("fee"),
                              model=h.get("model", {}).get("hull"), parts=h.get("model_parts", [])))
            hp_steps.append(int(hp))
        # gun line: every gun entry of every built configuration
        guns = []; nodes = []
        for c in t["configurations"]:
            if not c.get("guns"):
                gaps.append(f'`{t["id"]}` configuration `{c["id"]}` ({c["name"]}) is a placeholder: planned, no guns in the data yet'); continue
            e_ab = (c.get("abilities") or {}).get("E")
            for e in c["guns"]:
                gf = gun_files[e["gun"]]
                if e.get("stock"):
                    xp, fee = c.get("xp"), c.get("fee"); slot = c.get("slot") or "stock"
                else:
                    xp, fee = e.get("xp"), e.get("fee"); slot = e.get("slot") or "option"
                tag = e.get("tag") or c.get("tag")
                if not tag: gaps.append(f'`{t["id"]}` gun `{e["gun"]}` has no tag')
                fitted.setdefault(e["gun"], []).append(t["id"])
                dflt = _round_of(gf, gf.get("default_ammo", "ap"))
                unlocks = []
                for a in e.get("ammo", []):
                    r = _round_of(gf, a["id"])
                    if r is None: gaps.append(f'`{t["id"]}` round `{a["id"]}` of `{e["gun"]}` has no pen_mm'); continue
                    r["xp"], r["fee"] = a["xp"], a["fee"]; unlocks.append(r)
                    offered.setdefault(e["gun"], set()).add(a["id"])
                mag = gf.get("magazine")
                key = f'{t["id"]}/{e["gun"]}'
                D.GUNS[key] = dict(name=gf["name"], dmg=dflt["dmg"], pen=dflt["pen"], shell=dflt["kind"], gt=0,
                                   mag=(mag["rounds"], mag["interval_s"]) if mag else None, today=None, reload=float(gf["reload_s"]),
                                   ammo=[(r["name"], r["pen"], r["dmg"], r["kind"], TAG.get(r["tag"], "real")) for r in unlocks])
                note = ""
                if c.get("stock") is False: note = f'Configuration: {c["name"]}'
                if c.get("stock") is False and e_ab: note += f' (E ability: {e_ab})'
                guns.append(dict(key=key, gun=e["gun"], name=gf["name"], slot=slot, tag=TAG.get(tag), xp=xp, fee=fee, note=note,
                                 default=dflt, unlocks=unlocks, mag=mag, e_ability=e_ab, cfg=c["id"]))
        order = {"stock": 0, "upgrade": 1, "option": 2}
        guns.sort(key=lambda g: order[g["slot"]])
        tank = dict(id=t["id"], name=t["name"], side=SIDE[t["side"]], tier=t["tier"], role=role, price=t["price"], hp=t["hp"], roof=hulls[0]["roof"],
                    today_front=0, reload_mult=reload_mult, hp_steps=hp_steps, hulls=hulls, live_guns=guns,
                    hull=[(h["name"], h["f"], h["s"], h["r"], h["tag"] or "real", "data", None, h["note"]) for h in hulls],
                    guns=[(g["key"], SLOT_KIND[g["slot"]], g["tag"] or "real", "have", None, g["note"]) for g in guns])
        tanks.append(tank)
    tanks.sort(key=lambda x: (x["tier"], x["price"], x["id"]))
    D.TANKS.extend(tanks)
    # the draft functions read these two through module globals: make them live
    D.hp_at = lambda tank, step: tank["hp_steps"][min(step, len(tank["hp_steps"]) - 1)]
    D.reload_of = lambda tank, gun: round(gun["reload"] * tank["reload_mult"], 1)
    # gun table: every gun file that some tank fits; rounds the file has but no tank offers are a gap
    gun_rows = []
    for gid, gf in gun_files.items():
        if gid not in fitted: gaps.append(f'gun file `{gid}` is fitted on no tank (unused)'); continue
        dflt = _round_of(gf, gf.get("default_ammo", "ap"))
        others = []
        for rid in gf["ammo"]:
            if rid == gf.get("default_ammo", "ap") or rid == "smoke": continue
            r = _round_of(gf, rid)
            if r is None: continue
            if rid not in offered.get(gid, set()): gaps.append(f'round `{rid}` ({r["name"]}) of gun `{gid}` is in the file but unlockable on no tank')
            others.append(r)
        mag = gf.get("magazine")
        gun_rows.append(dict(id=gid, name=gf["name"], default=dflt, others=others, dmg=gf["damage"], reload=float(gf["reload_s"]),
                             mag=(mag["rounds"], mag["interval_s"]) if mag else None, tanks=sorted(set(fitted[gid]))))
    return dict(tanks=tanks, guns=gun_rows, eco=eco, items=items, abil=abil, gaps=gaps, cap=cap, sell=float(eco.get("tank_sell_frac", 0)),
                hash=git_hash(data_dir))
