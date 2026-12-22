# Modular weapon art · T0–T3 review draft

2026-12-14 · [Direction](../decisions/0065-modular-visual-progression.md) ·
[Hull art](modular_hulls.md) · [Turret art](modular_turrets.md) · [Casemates](modular_casemates.md)

One shared starter slot per side. Branches begin at T1. The entries below
are **visual candidates** from sheet 05 of the December 14 art audit.
Dotted IDs are audit labels; plain IDs mean the base render. They describe
which image to review, not runtime paths or rules. An asterisk marks a
deliberately repeated placeholder. The playground still uses its existing map.

## Axis

Starter: `pz2`.

| Arcade family | T1 | T2 | T3 |
|---|---|---|---|
| Light | `pz2.G01` | `pz3` | `luchs.G02` |
| Medium | `pz4g.G02` | `pz4g` | `panther` |
| Heavy | `stug3` | `tiger1` | `jagdpanther.G02` |
| Autocannon | `pz2`* | `luchs` | `luchs`* |
| Howitzer | `pz3.G01` | `stug3.G03` | `pz4g.G05` |

## Allies

Starter: `stuart`.

| Arcade family | T1 | T2 | T3 |
|---|---|---|---|
| Light | `matilda2` | `crusader` | `m24` |
| Medium | `m4_75` | `comet` | `m4_75.G01` |
| Heavy | `m4_75.G05` | `pershing` | `m4_75.G03` |
| Autocannon | `stuart.G01` | `stuart.G01`* | `stuart.G01`* |
| Howitzer | `crusader.G01` | `churchill.G02` | `m4_75.G04` |

## Review before production

The 32 assignments draw on 28 source images. Different IDs do not guarantee
a readable change in silhouette. Check the Allied light row and Axis medium
T1/T2 first. The Allied sheet shows original paint, so colour differences
between US and UK art are not a reliable cue for the final look.

Prioritise the four repeated autocannon cells for a cosmetic study. Keep a
family icon and explicit tier label in the shop regardless of the result.
Prefer one recognisable family look with a clear UI cue over an unrelated
silhouette chosen just to fill a cell.

Before adopting variants, check the top candidates as complete game models
in the garage and at normal zoom. The isolated audit renders cannot confirm
that a mix reads correctly in motion or that a given variant is available
through the garage's base-only loader. T4–T5 art is deferred.
