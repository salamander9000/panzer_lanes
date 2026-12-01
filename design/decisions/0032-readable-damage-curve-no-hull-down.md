# 0032. Readable damage curve; HE always hurts; hull-down removed
- Status: Accepted
- Date: 2026-11-30
- Decided by: David (after playing the sandbox) + architect
- Area: game
- Supersedes: [ADR 0018](0018-hull-down-smaller-target.md); the low-cover part of [ADR 0014](0014-low-cover-and-shell-resolution.md); the partial curve of the [ADR 0006](0006-armour-faces-damage-curve.md) 2026-11-30 amendments; the HE rule of the [ADR 0020](0020-ballistic-shells-heat.md) amendment
- Amends: [ADR 0015](0015-hull-is-the-main-target.md) (no "aim at the turret when hull-down")

## Context
David, after playing:
- **Hull-down** "is not transparent where to shoot, it is really just random".
- **The partial-penetration drop-off** is too harsh: the 105 howitzer did 230 at 100 % pen and 86 at 99 %, then fell fast.

He wants a curve a player can calculate in their head, and HE that always does damage.

## Decision
- **Damage multiplier by penetration ratio** `r = pen / effective_mm` (shown as a % in the spread preview). It is piecewise linear, with every break point in `rules/armour.json`:

  | r | Damage | Slope |
  |---|---|---|
  | >= 100 % | 100 % (pen) | - |
  | 90-100 % | 90-100 % | -1 % per 1 % |
  | 80-90 % | 70-90 % | -2 % per 1 % |
  | 70-80 % | 40-70 % | -3 % per 1 % |
  | < 70 % | 10 % (chip, a scratch) | flat |

  Then the face multiplier and the ±10 % pen luck apply as before. Ricochet stays (AP / HEAT above the ricochet angle, unless overmatched).
- **HE rounds always do damage**: never a ricochet, never a chip. They use the same curve with a floor of 30 % (`he_min_mult` 0.30); below 70 % that means 30 %. Avoiding one-shots is a later balance job (pen and damage of the HE guns), not a rule.
- **Hull-down is removed.**
  - Low walls and hedges block **movement only**. Shells fly over them as if they weren't there, and sight already ignores them.
  - There is no extra spread, no aiming at the turret and no HULL-DOWN tag.
  - `high` obstacles (houses, cliffs, wrecks) still block shells and sight (amended David 2026-12-01: wrecks block shells, not sight).
  - The hull is the main target everywhere (ADR 0015); turret hits come only from high shots and arcs.

## Alternatives
- Keep hull-down as pure geometry (walls physically stop hull shots): still hard to read in play, and David preferred removing it.
- The smooth curve of the earlier amendment: not readable.

## Consequences
- Simpler rules: no `low_cover_m`, no `hull_down_vertical_mult`, no hull-down aim switch, no hull-down tag.
- Bots lose `hull_down` / wall cover. They use high cover (houses) and angling.
- The arena's low walls become movement obstacles only; maps may want more high cover later.
- The spread preview's % matches the table directly, so a player can estimate the damage.
