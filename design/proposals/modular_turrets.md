# Modular turret art · T0–T3 review draft

2026-12-14 · [Visual direction](../decisions/0065-modular-visual-progression.md) ·
[Hull roster](modular_hulls.md) · [Weapon art](modular_weapon_art.md). This is a proposed art mapping, not a component
purchase rule. One starter per side; the three rows are independent of hull choice.
T4–T5 art is deferred. Integrated casemates follow the hull, outside this roster.

## Axis

Starter: **Panzer II** (`pz2`).

| Branch | T1 | T2 | T3 |
|---|---|---|---|
| Light | Patrol (`pz2.T02`) | Luchs (`luchs`) | Luchs Scout (`luchs.T02`) |
| Medium | Panzer III (`pz3`) | Panzer IV (`pz4g`) | Panther (`panther`) |
| Heavy | Early heavy (proxy `tiger1`) | Heavy prototype (proxy `tiger1`) | Tiger I (`tiger1`) |

## Allies

Starter: **Stuart** (`stuart`).

| Branch | T1 | T2 | T3 |
|---|---|---|---|
| Light | Stuart Patrol (repeat `stuart`) | Chaffee (`m24`) | Open Scout (`m4_75.T02`) |
| Medium | Crusader (`crusader`) | Sherman (`m4_75`) | Comet (`comet`) |
| Heavy | Matilda II (`matilda2`) | Churchill (`churchill`) | Pershing (`pershing`) |

## What to judge

- The 20 slots use 14 base looks, three variants, one deliberate starter repeat
  and two temporary heavy proxies. No new heavy art in this pass.
- The dotted IDs are the December 14 visual audit's tile IDs, not runtime paths.
  The garage currently loads only base files. The audit renders show existing
  paint; the proposed shared Allied colour is a separate proof.
- The first Axis Patrol change is subtle. Keep the starter exception if the T1
  change is difficult to see. Check the T3 Scout outline against T2 at game zoom.
- The open Allied Scout is a deliberately different silhouette. If it reads too
  large for the light row, prefer the existing Chaffee as a stand-in. Compare
  the two over the same base before deciding. The alternative medium T3 is
  `m4_75.T05` if the Comet looks too similar to the Churchill at game scale.
- Judge tiers independently of faction paint. The proposal grants no gameplay
  differences, and the art shown alone has not been tested in every combination.
