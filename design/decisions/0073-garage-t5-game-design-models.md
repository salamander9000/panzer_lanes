# 0073. Tier 5 of the modular garage: ten garage-only `gx_*5` models, led by real photos

- Status: Accepted (David picked the ten looks and authorised the production on 2026-12-22; look review pending in [APPROVALS](../APPROVALS.md) A72)
- Decided by: David (the selections, the T30 hull redesign, five distinct weapon looks per side, no gameplay or national modifiers),
  orchestrator (asset split, ids, generic names, tests)
- Extends [0071](0071-garage-t4-game-design-models.md) and [0067](0067-garage-only-game-design-models.md) (the `gx_*` asset contract) to T5;
  joins per [0066](0066-garage-visual-joins.md); attached details per [0072](0072-attached-details-rule.md).

## Context

T5 was the last tier of the [modular garage](../specs/modular_garage.md) with labelled stand-ins and the wedge proxy. A first concept round was
rejected as too generic. For the second round David chose from sheets drawn next to licensed photos, and asked for one correction: the heavy
Allied hull did not look like the vehicle it is named after.

## Decision

- **Selections** (sheet number and option of the reference round):

  | Slot family | Axis | Allies |
  |---|---|---|
  | light | 01 A, RU 251-inspired: `gx_ax_light5` | 04 A, T92 light tank-inspired: `gx_al_light5` |
  | medium | 02 B, Leopard-inspired: `gx_ax_medium5` | 05 B, M48-inspired: `gx_al_medium5` |
  | heavy | 03 B, Maus-inspired: `gx_ax_heavy5` | 06 A, T30-inspired, **hull redesigned**: `gx_al_heavy5` |
  | medium casemate | 07 A, Jagdpanther line: `gx_ax_medium5_cm` | 09 A, fictional derivative of the medium hull: `gx_al_medium5_cm` |
  | heavy casemate | 08 A, fictional casemate on the heavy hull: `gx_ax_heavy5_cm` | 10 A, T28-inspired, turretless, two belts a side: `gx_al_heavy5_cm` |

- **Photos lead.** Where the chosen illustration and a photo of a real vehicle disagree, the photo wins. The T30-inspired hull is designed from
  the photos, not from the illustration or from another of our models, and had its own photo checkpoint before any detail work. The heavy casemate has its
  own hull and shares none with it.
- **Same asset contract as T4** (ADR 0067 / 0071): hull, turret and gun of a family from one model; the autocannon a `Gun_*` part of the light
  model's variants glb, the howitzer of the heavy model's; casemates whole `_cm` models. Garage-only: no `data/tanks` file, match, sim or stat change.
  Ids and files of T0-T4 stay as they are.
- **Names stay generic** and end "(game design)": Falke, Adler, Behemoth; Kestrel, Sentinel, Titan, Rampart. The inspiration is named here and in the model
  READMEs only. No real figures for weapons anywhere.
- **Photos stay local.** They are references to look at, never traced, projected or committed; comparison sheets that show them live in the git-ignored
  `review/` folder.
- **Attached for real.** Earlier checks measured box parts only and passed round parts, tracks and running gear that hung in the air. All ten models pass
  `check_loose_parts.py` with nothing hanging and no known gap, however small; it is mandatory before a bake
  ([MODEL_GUIDE 1.10](../process/MODEL_GUIDE.md#110-checks)). The track seating lives in the T5 builder modules; the shared track code is unchanged, so T0-T4 rebuild as before.
- **Period:** several inspirations are later than 1945. David chose them knowingly for the top tier; this is no precedent for the match roster.
- **Tests:** `COMPLETE_MAX_TIER` = 5: 136 assignments (13 slot families x 5 tiers x 2 factions + 2 x 3 starters), none a placeholder; T0-T4 art ids pinned in
  `tests/unit/garage_art_contract.gd`; the stand-in and wedge code paths stay tested through a synthetic placeholder tier. No limit was relaxed.

## Consequences

- The garage has no placeholder tier left; the wedge proxy remains only as a fallback for missing art.
- Ten more garage-only models to maintain; they copy or import builder code, so changes to a host tank do not reach them automatically.
