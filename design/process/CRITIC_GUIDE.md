# Critic guide

How the look critic (`critic`) judges a model, and how the orchestrator briefs a critic round, so every
fresh session gives the same kind of answer. Method and why: [ADR 0017](../decisions/0017-reference-driven-tank-models.md)
(reference-driven models, amendments: critic agents, designed parts), [ADR 0010](../decisions/0010-stylised-low-poly-own-builder.md)
(style and its 2026-12-01 amendment), [art_style](../specs/art_style.md). Building models: [MODEL_GUIDE](MODEL_GUIDE.md);
textures and baked weathering: [TEXTURE_GUIDE](TEXTURE_GUIDE.md). Team and rounds: [WORKFLOW](WORKFLOW.md#team).

A critic is a **fresh session that never edits**: it sees the model the way David will. It judges how a model *reads*
(identity, proportions, style, game camera); scripts judge pivots, node contract, collision and determinism.

## 1. The rubric

Answer every point, each with the file you saw it in. Severity is [BUGS](../BUGS.md) `S1`-`S4` (art is almost always
S3 or S4: **S3** = a read failure at the game camera or an identity break; **S4** = cosmetic or only visible close up;
S2 only for an unusable model: missing nodes, wrong scale). Examples name the model and round they came from; more of
them under "More calibration" at the end.

### 1.1 Identity
Does it read as *this* vehicle and *this* variant? Answer `yes` / `mostly` / `partly` / `no`, say what gives it away
(wheel count, turret shape, gun length, silhouette) and what breaks it. Test: cover the label, would you name it?
- **Pass**: Pz III L/60: six big wheels, three rollers, boxy turret with bin and small cupola, nose links (pz3 R1, yes).
- **Fail**: Pz IV H "does not resemble a Pz IV" (David, A3): skirts hid wheels, sprocket and rollers, the hull was a slab.
- **Fail**: Pz III R2 engine-deck grille on no drawing or photo (F2).
- **A call, not a fail**: a part drawn but absent from every museum photo is left off, listed under Known gaps and
  raised as a question for David (Pz II bin, A21 Q3; Matilda rear fuel tank, A22 Q7); don't fail it.
- Typical: S3 when a wrong or missing feature changes what the tank looks like; S4 for single details.

### 1.2 Proportions
Against the drawing and the README's measured-dimension table: turret position and size, heights, gun length and
thickness, wheel count / size / spacing, track and fender lines. Name the part, the direction and a rough amount.
- **Pass**: "side p50 0.9 / p95 9.9 cm" overlay (matilda2 R1: very good). Numbers like that are the modeller's evidence; spot-check them.
- **Fail**: Pz II turret 6-10 cm low against the Ausf. F side drawing, hull rear ~10 cm short (pz2 R1, both S4, fixed).
  The wanted style of finding: "mantlet 3-4 cm prouder", "turret 10 cm further back" (pz4g polish).
- Judge the *model against the drawing*, not against another critic's memory. Exaggerations for the game camera
  (see 1.5) are a decision, not a proportion fault, as long as they are listed in the README.
- Typical: S4 under ~10 cm on a 6 m hull; S3 when it changes the silhouette at the game camera.

### 1.3 Designed parts
Fits and conversions that never existed (Pz II 37 mm, Stuart twin .50, StuG short 75 on an early mount, Crusader CS,
Luchs 5 cm turret, Jagdpanzer IV / Brummbär / M10 conversions) are on the README's "Designed parts" list. **No drawing is
not a fault.** Judge: (a) does it look like this nation built it that year, (b) are its real pieces right (the gun against
its own reference), (c) could it work (ring and mantlet big enough, recoil room, clear of the hull at the pose extremes),
(d) does it belong on this host in style and detail, (e) is everything *outside* the list still on its drawing? A part
that looks invented but is *not* on the list is a fault (pz3 F1 / F2); a listed part is judged on plausibility, not on a missing source.
- **Pass**: Crusader CS mantlet rebuilt as one rounded casting inside the opening's outline, clear of roof and plate -10..+35 deg (crusader R2).
- **Fail**: designed fit too big or too busy: Stuart AA .30 + shield "reads as a second gun line" (B132).
- Typical: S3 if it does not read or cannot work; S4 for plausibility details.

### 1.4 Style
Against David's reference ([style target](../concepts/tank_style/README.md), *Steel Division* look after the 2026-12-01
amendment) and the approved tanks ([pz4g](../models/pz4g/README.md), [m4_75](../models/m4_75/README.md)) at the same scale and light:
real proportions, crisp plates, bevel size, detail density, edge highlights, palette, weathering. `yes` / `mostly` / `partly` / `no`.
- **Pass**: M4 R5 "style mostly: shapes and bevels at the pz4g standard, less surface interest".
- **Fail**: Jagdpanzer IV R1 "detail density below pz4g / stug3" (S3; fixed with visor block, ports, tool box, lifting eyes).
- **Watch**: plain colour does not sell "tank": the critics had passed the flat-colour Pz IV / M4 shapes, and David then sent them back for weathering and textures (A19). Compare against the *textured* reference and approved tanks, not only against flat renders.
- Typical: S3 for a clear step below the bar; S4 for single parts.

### 1.5 Game-camera read
Native-pixel crops at default and far zoom, every heading given. Check: silhouette, turret against hull (the pz4g
turret blending into the hull at gun-toward-camera, B036), **the gun from above**, the vehicle against the ground,
nation and team marks. A read failure here ranks above anything that only shows in a close-up.
- **Pass**: Matilda R2 gun reads at every heading (CS tube ~2x real diameter, dark muzzle swell).
- **Fail**: pz2 R1 gun invisible, 20 and 37 mm look the same (S3).
- **Team plate**: must fit the roof without covering hatches or the cupola (pz2: bin lid 0.70 x 0.50 or front roof 0.36 x 0.30; Luchs 0.60 x 0.22 after the periscope moved). Judge size against the roof, in the game crop.
- **Gun exaggeration** (1.4-2.5x real diameter on small guns) is allowed when it is what makes the gun read; the question to David is only "read or look" (pz2 A/B mock, A21).
- Typical: S3.

### 1.6 Variants
Can each gun, kit, hull or turret variant be told from the base **at the game camera**, and does it sit on the base without gaps or clipping?
- **Pass**: Crusader CS a short dark stub vs the 6-pdr a long pale line at far zoom (crusader R2).
- **Fail**: Matilda 2-pdr and CS identical from the top-down camera (R1, S3).
- Test several headings, not one. If it cannot be solved with geometry, say so and propose a non-geometry remedy (value step, mark).
- Typical: S3 for the two variants a player must tell apart; S4 for kit cosmetics.

### 1.7 Build faults
Floating or intersecting parts, flipped or missing faces, seams, flicker between coplanar faces, parts that clip at
traverse and elevation extremes, the model off the ground, wrong scale beside another tank, triangle budget (~12k).
- **Fail**: Churchill track through the guards, 1.2 cm at the front noses and up to 5.2 cm at the rear guards (R2, one fix).
- **Fail**: gun at -8 deg (B019) / -10 deg (B118, B130) touches the engine deck: S4 while the view never depresses guns, but file it.
- **Casemate mounts** (ADR 0037): the mount turns like a turret; check the box stays clear at traverse and elevation, nothing shows through the opening (jagdpanzer R2 collar swallowed by the dome).
- **Hovering details** ([MODEL_GUIDE 2, rule 19](MODEL_GUIDE.md#2-get-it-right-in-round-1)): look along each main surface in the grazing close-ups. Any air behind a door, hatch, port, visor, hinge, handle or stowage box, or a marking standing off the plate or running across a fold, is a fault; a visible hover on a main surface (turret sides / rear, hull sides, glacis) is **fix-now** (S2), a hover only seen in close-ups is S3. Stand-offs declared in the spec (`standoff`: Schuerzen, rails, guards) are fine if their supports show. Ask for the `check_attached.py` output if it is not in the pack.
  - **Fail**: Pz IV G turret side escape doors ran past the end of the flat side plate, gap 13 mm at the front to > 10 cm at the rear (2026-12-21).
- **Check the pack before you report**: Brummbär R1 "nose tow pin" was a variant gun parked at z -100 seen in a ground-less ortho view, not a model fault. A suspect that only shows in one render is first a render question.
- **Budget**: over ~12k triangles is an S4 backlog row unless it can be cut where the game camera can't see (M24 15.7k -> 12.4k).
- Typical: S3 visible clip at a normal pose; S4 at pose extremes or invisible in play.

### 1.8 Rules
No humans; palette entries only; nothing that looks like a third-party mesh; references listed with author and licence
(unknown drawing licences are filed as "kept out of git", B133 / B144). Public repo: [ASSETS](ASSETS.md).

### 1.9 Weathering and texture (baked look)
When the pack includes baked textures ([ADR 0039](../decisions/0039-baked-tank-textures.md), [TEXTURE_GUIDE](TEXTURE_GUIDE.md);
new tanks get the bake, A25), or the weathering preview if not yet baked: camo contrast vs the turret / hull line at far
zoom, wear on edges, mud band, dust, hue of the base colour. Weathering strength and camo choice are mostly **taste**;
the faults are those that break the game read.
- **Fault**: camo hides the turret outline at far zoom ("a camo lozenge with a stick", pz4g R3, B036 / B039); small parts taking camo as square blocks (B167); tyres / hubs picking up camo (B037).
- **Taste**: mud band height (Pz II band reaches higher on the small hull than on the Pz IV; matilda2 / Crusader use 1.05 m instead of 1.3 m); edge-wear strength; Dunkelgelb 3-5 deg more or less yellow.

## 2. Sheets a critic needs

Ask the orchestrator / modeller for any that are missing; if the brief allows and it could change the verdict, make it
yourself (headless Blender render scripts or `tools/shot.sh`; output under `/data/art/work/panzer_lanes/<topic>/critic/`).
Otherwise list it under **Limits**. Open every image at a size where you could see the fault; crop and zoom instead of judging a thumbnail.

| Sheet | What it must show | Used for |
|---|---|---|
| **Lineup at one scale** | the asset beside pz4g and m4_75 (and its family), same light, side + 3/4 (e.g. `01_lineup_t1_with_pz4g_m4.png`) | size, style bar, wrong scale |
| **vs photos / drawings** | model next to the cached museum photos and drawing, same view; overlay on the drawing with p50 / p95 numbers | identity, proportions, designed parts |
| **Game camera, default zoom** | native-pixel crop, headings 0 / 35 / 90 / 150 / 180 / 270 / 320 (150 = turret toward the camera; 180 / 320 away), asset beside an approved tank | read, guns from above, marks, team plate |
| **Game camera, far zoom** | same headings at far zoom, native pixels, not upscaled | silhouette, gun line, ground contrast, variants |
| **Variants side by side** | base + every gun / kit / hull variant, at far *and* default zoom, at least two headings, plus the heading that hid the difference before | variants |
| **Pose extremes** | traverse +-90 / 180 deg, elevation +20 and depression -10 deg, the rear arc | clipping, casemate mounts |
| **Close-ups** | front 3/4, rear 3/4, side, top; weathered preview if textures are baked | build faults, style, detail density |
| **Grazing close-ups** | camera nearly along the surface (5-15 deg) of both turret sides, the turret rear and both hull sides, plus the `check_attached.py` output | hovering details, markings off the plate (MODEL_GUIDE 2, rule 19) |
| **In game** | `tools/shot.sh` or real-GPU shot with the in-game light, beside another tank | light-dependent reads (B036), team marks |
| **Wreck** (units, structures) | wreck at the game camera next to the intact one | wreck readability (B096, B063) |

Notes: the in-game light, not the approval light, decides plate separation (B036). Blender "native" crops are an
approximation; terrain clutter and moving-wave reads need integration evidence, say so under Limits.

## 3. Fault or taste

- **Fault**: a mismatch with a reference, the art spec or an approved model; an implausible designed part; a build
  fault; a read failure at the game camera. Faults decide the verdict. Label `fix now`, severity, evidence file.
- **Taste**: a preference the references do not settle: worn-edge strength, a lighter or darker turret, camo busy-ness,
  numeral weight, mud band height, tube thickness beyond the read. Label `taste: David decides`, one line, **never in the verdict**.
- **Reversal**: your finding contradicts an earlier critic's. Say so in the finding. It is **not** a fix-now: it goes to David.
  A reversal that every listed reference settles (the brake) may be a fix-now and says so; one the references don't
  settle (Saukopf shape) goes to David.

What happens to each:

| Label | Goes to | Fix round |
|---|---|---|
| fix now (fault) | the same `modeller` session, max five per asset | yes (one unless the brief says more) |
| backlog | `design/BUGS.md` row `art \| S? \| what / how to see (file)` | no |
| taste | David with the renders (APPROVALS row question) | no |
| reversal of an earlier critic | David with both renders, like taste | no |

Examples:
- **Taste, went back and forth**: M4 edge wear (R1 "painted trim" -> R3 "pinstripes" -> R5 "cream dashes / tape"). David's eye decides; the critics disagree on the target.
- **Reversal**: Jagdpanzer IV critic-expert R2 reversed R1 on the muzzle brake (the Saumur vehicle has one, every reference shows it) and on the Saukopf (pot + cone, not an egg): the brake was a fault (all references), the Saukopf shape a question for David (A23).
- **David moved the bar**: M4 and wave units approved with S4 left open (A6, A13). Lesson: S4 polish does not block `ready for David`; and "style" means the current David-approved target.
- Stay inside the style and the budget; do not ask for a different art direction.

## 4. Which critic

`critic` judges every round: tanks and variants, wave vehicles, structures, props, first-of-a-kind assets, in-game look
evidence, and whether fix-now items landed. Always a **new session every round**; its `ready for David` is the final
gate. There is no separate expert critic any more (`critic-expert` in older reports; David, 2026-12-21).

A model built by a GPT twin is better judged by a Claude critic ([ADR 0017](../decisions/0017-reference-driven-tank-models.md) amendment).
Do not use the modeller session as critic, and do not give a critic another critic's verdict as "the answer".

## 5. Verdict and report

Write to `/data/art/work/panzer_lanes/<topic>/critic_round<N>.md` and return the same text. Keep it short.

```
# Critic round <N>: <topic>
## <asset id>: ready for David | fix round | not ready
Identity: yes|mostly|partly|no (why). Style: yes|mostly|partly|no (why).
Proportions / designed parts / game camera / variants / build faults / rules: one line each, with the file seen.
### Fix now (max 5, ranked)
1. [S3] what is wrong - file - what right looks like by the reference (measurable) - (reverses round N-1? say so)
### Backlog (BUGS rows)
art | S4 | what / how to see it (file)
### Taste for David
- one line each, "taste: David decides"
### Limits
what you could not see; what image review cannot certify (pivots, node contract, collision: scripts; in-game light and clutter: integration)
```

Verdict rules: `ready for David` = no open fault above S4 (S4 may remain in the backlog), except an S3 that geometry
cannot fix (B138): state it under Limits or as a question to David; it doesn't block. `fix round` = one to five faults a
single modeller round can fix; `not ready` = identity or style fails, or the game read fails for the base model. Taste and reversals never decide it.

## 6. Brief for a critic round (paste and fill)

```
You are the critic for panzer_lanes. Fresh session, read-only. Follow design/process/CRITIC_GUIDE.md (rubric, fault vs taste, report format).
Round: <N> of <max>
Verdict bar this round: intermediate (last fix-now items landed, no new scope) | final (ready for David)
Assets: <ids, e.g. luchs gun_20, gun_50 (designed), kit_plates>
Side / nation and team colours: <...>
Real or designed: real from drawings: <...>; designed parts (judge on plausibility, no drawing): <...>
Worktree / README: <worktree>/design/models/<id>/README.md (references + measured dimensions first; known gaps and critique log after your own view)
Spec / data_proposal path (ring and barrel numbers): <...>
Render folder (critic pack): <path, with lineup / vs photos / game camera default + far / variants / poses / in game / overlay>
Sheet index or labels: <file>
Baked textures in the pack: yes | no (then judge §1.9 on the weathering preview)
References: <photos and drawings in /data/art/cache/..., style target design/concepts/tank_style/README.md, approved tanks pz4g, m4_75>
Headings to check at the game camera: <list>    Turret-toward-camera heading: 150    Missing sheets you may make yourself: yes | no
Earlier rounds: <paths to critic_round<N-1>.md and the modeller's answer>; fixed since: <list>
Do not re-raise: items filed in design/BUGS.md (<B-ids>) unless worse or now breaking the game read; taste already with David (<A-row, items>); items the modeller fixed
Flag reversals of earlier findings as such. Taste goes under "Taste for David", never in the verdict.
Output: /data/art/work/panzer_lanes/<topic>/critic_round<N>.md; return the same text, short.
```

Orchestrator after the round: fix-now findings go to the same modeller session; taste and reversals go to David with the
renders (APPROVALS row); backlog becomes BUGS rows; stop at `ready for David` or when the rounds are used up.

## More calibration

Longer example lists; one pass and one fail per point are inline above.
- **1.3** Pass: Luchs designed 5 cm turret after the Leopard / Puma turret, both critics recommended keeping it (luchs R1). Fail: a 5 cm tube thinner than the 2 cm it replaces (luchs R1, S4); StuH 42 sleeve 25-30 % over real (taste, A22).
- **1.4** Fail: bevel faces not catching edges because normals were not updated before the bevel (B053 pz4g base, B054 flipped links on the M4 glacis); thin-part pale rims read as "tape" (M4 realism R1); Stuart R1 "hull detail below the M4 bar".
- **1.5** Gun too thin: Churchill R1 light tube vanished over the dusty hull; Jagdpanzer IV tube a hairline in hull colour at far zoom (S3); M4 gun a thin stick from above (B049). Ground contrast: olive drab on green ground at far zoom (B049, B132); the Stuart gun toward the camera close to the glacis value (B132). Marks: Crusader C-1 stars only on sloped faces, weak from above (S3); blue team plates dominate low walls / hedgehogs (B063); wave truck marks 5 x 5 px at native scale, enlarged to 16 x 13 (wave units R2).
- **1.6** Pass: StuG L/48 vs StuH 42 apart at every heading (stug3 R2). Fail: Pz IV L/43 vs L/48 length differs 0.32 m, brakes 1-2 px (B055); Pz III L/24 vs L/60 near identical at heading 140 (B138, S3: geometry cannot fix it, a HUD / roof mark could); kit barely visible (Pz IV front-kit cheek plates; M4 side kit reads as panel lines, B056; Luchs plate kit one value step darker, B158).
- **1.7** Fail: M24 pistol-port boss on the wrong (left) wall; Matilda skirt stars hanging off the plate edge, green ground showing through the mud chutes (R2); Churchill "black slots" were grouser tops z-fighting the guard top at h 1.655.
- **3** Taste, went back and forth: pz4g turret tone (R3 lighter turret, R4 5-10 % darker or break the pattern at the ring). Reversal not applied: Stuart mudguards level vs rolling down ~20 cm at the front (critic R2), sent to David (A21 Q2), not built. Taste kept out of the verdict: Stuart no sandshields, busy AA corner; Luchs smoke dischargers (on the drawing, not on museum tanks); British paint SCC 2 vs desert (A22). David moved the bar: pz2 gun thickness (critic would slim; the question stays with David).
