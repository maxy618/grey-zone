# Vehicle Pipeline — Research → Reference → Model → Godot → Data → Ship

**Status: NORMATIVE.** This document is mandatory pre-work and acceptance
procedure for creating **any** vehicle or object in grey-zone (aircraft,
ships, ground vehicles, missiles, stations, props with moving parts).
It applies to every future agent and human contributor. No vehicle is
"done" until every gate below passes and the evidence is committed.

Canon example (style and scale language): M1 I-16 Type 24 —
`models/i16_type24.glb`, build script `models/blender/build_i16.py`,
evidence `qa/evidence/blender/i16_type24_v01/`.

---

## 0. Golden rules (non-negotiable)

> "Сначала проводится исследование, а затем уже делается техника.
> Исследуется абсолютно всё: каждый подвижный элемент, каждое
> какое-то физическое свойство, всё остальное. Во-первых. Во-вторых,
> нужно иметь несколько фото как референсов, как выглядит эта техника,
> и затем по этим фото уже делать 3D-модель."
>
> Research FIRST, modelling SECOND — always. Everything is researched:
> every movable element, every physical property. Several reference
> photos of the real machine are collected first; the 3D model is then
> built from those photos.

1. **Research before modelling. Always.** No Blender/Godot geometry is
   created until the research gate (§3, Gate R) passes.
2. **War Thunder Wiki is the source of truth for numbers** (dimensions,
   performance, armament, limits). Real-world/Wikipedia data and photos
   are **visual reference only**. On any conflict, WT Wiki wins.
3. **No magic constants.** Every tunable lives in a named data resource
   (`AircraftData`, `WeaponData`, `PlayArea`, `FlightTuning`,
   `MapConfig`, …) or a named top-of-script constant with a source
   comment. New vehicle = new data + new model, **zero changes to
   shared systems code**.
4. **Every movable element is a separate pivot/part** with correct
   hinge, range and limits. No merged/faked moving surfaces.
5. **Nothing is "done" without visual QA**: Blender renders **and**
   Godot screenshots/video, compared against the saved reference pack,
   with a written defect log (§7).
6. **Commit and push per milestone** (§9). Uncommitted work does not exist.

---

## 1. Scope and definitions

- **Vehicle/object**: any modelled entity that will move, fly, shoot,
  retract, rotate or otherwise articulate in-game — aircraft first,
  but ships, ground vehicles, missiles and grouped formations are
  first-class citizens of this pipeline. Design data so aircraft-only
  assumptions are never hardcoded into shared schemas.
- **Research pack**: saved reference images + `research_notes.md`
  (§4). URLs alone are not a research pack.
- **Completeness checklist**: the mandatory table in §5. It is the
  contract between research and modelling.
- **Pivot contract**: named Empty pivots in Blender, exported as nodes
  in the GLB, driven from Godot (§6.3).

---

## 2. Sources of truth and conflict resolution

| Question | Source of truth | Visual reference only |
| --- | --- | --- |
| Dimensions, mass, performance, armament, limits | **War Thunder Wiki unit page** (e.g. `wiki.warthunder.com/unit/i-16_type24`) | Wikipedia, museum photos, drawings |
| Shape, proportions, stations, colours, markings | Photos/drawings of the real machine (saved in the research pack) | — |
| Style (boxes-only, flat colours, scale language) | M1 I-16 canon (`models/blender/build_i16.py`) | Real-world realism is **never** a goal |

Rules:

- If WT Wiki and a photo disagree on a **number**, WT wins and the
  disagreement is noted in `research_notes.md`.
- If WT Wiki is silent on a **visual** detail, photos decide.
- Never invent a number. If a value cannot be sourced, record it as
  `UNKNOWN — to verify` in the checklist and block the gate; do not
  guess silently.

---

## 3. Phase R — Research (Gate R: nothing is modelled before this passes)

Research is exhaustive by design: **every movable element, every
physical property, everything.** Minimum coverage:

### R1. War Thunder Wiki capture (performance source of truth)

Open the unit page and record, with the URL and access date:

- Dimensions: span, length, height, wing area (aircraft).
- Mass, engine type and power, propeller/rotor if any.
- Speeds: max speed (and altitude), climb, ceiling, turn time,
  takeoff run — marked **reference-only** where WT presents them as
  display stats (they document targets; physics inputs are the locked
  fields, cf. `scripts/flight/aircraft_data.gd` header).
- **Limits**: gear IAS limit, flap IAS limit **per flap setting**,
  max IAS, max Mach, G limits, WEP availability and behaviour.
- **Armament**: every gun/cannon/missile — count, calibre, positions
  (synchronized cowling vs wing vs fuselage), rate of fire, ammo load,
  belts, suspended-armament options. Count and positions are modelling
  requirements, not trivia (see §10 for the I-16 failure this prevents).

### R2. Photo sets (visual reference)

- **≥10 photo sets per research query**, across **multiple queries**
  (overall aircraft, cockpit, cowling/engine, armament close-ups,
  landing gear, tail unit, each movable surface).
- **Multiple angles**: front, rear, left, right, top/plan, 3/4 front,
  3/4 rear — plus detail close-ups per subsystem.
- **Multiple distances**: full-machine shots for proportions, mid-range
  for stations, close-ups for hinges, barrels, gear bays, cockpit.
- Sources: museum/walkaround photography first; three-view drawings
  and kit plans as proportion cross-checks (label them as drawings).

### R3. Video / motion (when viewable)

- Flyarounds, walkaround video, gear/flap deployment footage, prop
  spin — anything showing **motion** of movable elements.
- Record what was actually viewable (URL + timestamped observations:
  hinge direction, travel, sequencing e.g. gear doors).
- If no motion footage exists for a surface, state so explicitly in
  `research_notes.md`; infer hinge/range from photos + WT limits and
  mark the inference as such. Never fabricate an observation.

### R4. Movable-element inventory (the core of the gate)

For **each** movable element, record one row:

| Element | Hinge axis | Range / travel | Direction | Limits (IAS/Mach/G) | Linked parts |
| --- | --- | --- | --- | --- | --- |

Examples of elements that must appear when present on the real machine:
propeller/rotor, ailerons (incl. flaperons), flaps per side and per
setting (combat/takeoff/landing), elevator, rudder, trimmers, main
gear legs (retraction direction: inward/aft/forward), gear doors,
tailwheel/nosewheel (fixed or retractable, steering), canopy, weapon
stations, turrets, missile fins, ship rudders/propellers, etc.

### R5. Physical-property inventory

Dimensions and proportions (with measured ratios from three-views),
construction/materials as visible, cockpit type (open/enclosed),
engine/intake/exhaust layout, markings/insignia placement, lights,
antennas, pitot tubes, mirrors, steps/handles — everything visible in
the reference pack that could be asked about later.

### R6. Proportion extraction

From three-views/photos, derive station dimensions (fuselage widths,
chord splits fixed/moving, hinge-line position, gear stance, cockpit
station) and write them as named values with their source. These
become the named constants of §6.2.

### Research deliverable and Gate R

- `qa/evidence/blender/<vehicle>_vNN/research_notes.md` (§4 template)
  + saved reference images (§4).
- **Gate R passes only when** every row of the §5 checklist has a
  sourced answer (or an explicit `none / N/A — reason`). Modelling
  before Gate R is a pipeline violation, however good the intentions.

---

## 4. Phase P — Reference pack requirements

Layout (versioned, never overwrite a previous version):

```
qa/evidence/blender/<vehicle>_vNN/
  research_notes.md        # mandatory; template in Appendix A
  inspect_notes.md         # filled in Phase G (§7)
  references/              # saved reference photos/drawings (local copies)
    ref_front.jpg  ref_side_port.jpg  ref_top.jpg  ref_cockpit.jpg  ...
  view_front.png view_rear.png view_left.png view_right.png
  view_top.png   view_hero34.png
  close_*.png              # per-subsystem close-ups
  turntable.mp4  turntable_frame_*.png
```

Requirements:

- Reference images are **saved locally** in `references/` (not only
  linked), named by view/subject. Minimum views: front, rear, port,
  starboard, top, 3/4 front, 3/4 rear, plus a close-up per subsystem
  in the checklist (cockpit, engine/cowl, gear, tail, armament).
- `research_notes.md` must contain: WT Wiki numbers used (with URL +
  date), full source list with URLs and angles checked, silhouette
  cues confirmed from photos, the R4 movable-element table, the R5
  physical-property notes, and proportion/station values.
- The reference pack is the **visual court of appeal** for every later
  phase: if a modelling/QA dispute arises, the pack decides.

---

## 5. Completeness checklist (the gate — copy per vehicle, Appendix B)

One row per item that exists on the real machine. Columns:
**Researched** (source in research_notes) → **Modelled** (node/pivot
in the build) → **Verified** (QA evidence file). An item may be
`N/A` only with a written reason (e.g. WEP has no geometry).

| # | Item | Researched? | Modelled? | Verified? |
| --- | --- | --- | --- | --- |
| 1 | Overall dimensions vs WT (span/length/height, ±0.15 m/axis) | | | |
| 2 | Silhouette/proportions vs reference pack | | | |
| 3 | Propeller/rotor/engine: hub, blades, spinner, intakes, exhausts | | | |
| 4 | **Armament: every gun/barrel/muzzle — count and positions match WT** | | | |
| 5 | Suspended armament / hardpoints (if any) | | | |
| 6 | Each control surface as separate pivot (ailerons/flaperons, flaps L/R per setting, elevator, rudder, trimmers) | | | |
| 7 | Landing gear: each leg, retraction direction, doors, tailwheel/nosewheel | | | |
| 8 | Cockpit: opening/canopy, windscreen, seat, panel, sight, headrest/armour | | | |
| 9 | Lights, antennas, pitot, mirrors, steps (if any) | | | |
| 10 | Markings/insignia placement | | | |
| 11 | Limits encoded in data (gear IAS, flap IAS per setting, Mach, G, WEP) | | | |

**Gate rules:**

- Nothing is modelled until its row is *Researched*.
- Nothing is declared done until its row is *Verified* against the
  reference pack **and** Godot evidence (§7).
- A missing row discovered late (the I-16 machine guns, §10) reopens
  the milestone: research addendum → model fix → QA re-verification.

---

## 6. Phase M — Modelling in Blender

### 6.1 Style canon (M1 I-16 — boxes-only cubic)

- **Every part is a box / rectangular prism** (`primitive_cube_add`
  only). No cylinders, discs, spheres, cones, curves-as-mesh.
  Curves/tapers/round tips are expressed as **stepped boxes**.
- **Flat colours only**: flat Principled materials, **zero textures**,
  no realistic detail, no fine greebles. Same flat palette language
  and **same scale language** as the I-16 (1 unit = 1 m).
- **Proportion discipline**: bounding box within ±0.15 m/axis of WT
  dimensions; silhouette checked against the reference pack, not
  against memory.

### 6.2 Named tunables, zero magic numbers

- All dimensions/sizes/positions are **named constants at the top of
  the build script**, each with a source comment (WT value or photo
  station). No bare numbers inside build logic (SPEC §2.1 rule,
  already practised in `build_i16.py`).
- The build script (`models/blender/build_<vehicle>.py`) is the
  **source of truth**; `.blend` and `.glb` are its outputs. Never
  hand-edit the GLB. The script must run headless and deterministically
  (`blender -b --python models/blender/build_<vehicle>.py`) and print
  measured bbox + pivot lines (the `I16_BBOX` / `I16_PIVOT` pattern).

### 6.3 Pivot contract

- One **Empty pivot per movable element**, exact contract names,
  rest rotation 0, children parented to the pivot (gear doors follow
  gear legs; blades rooted inside the spinner; surfaces hang from
  their hinge line).
- Axis conventions (document them in the script header):
  Blender X=right, Y=aft (nose −Y), Z=up; Godot X=right, Y=up,
  Z=aft (forward −Z). The glTF exporter converts; **hinge axes/signs
  are defined and tested Godot-side**.
- Armament: barrels are boxes too. Count and stations must match the
  researched WT layout exactly; provide named **muzzle nodes** for
  `WeaponData` mounting. Wing guns belong to the fixed wing, cowling
  guns to the fuselage — never parented to a moving surface unless the
  real gun moves with it.
- Print every pivot location from the headless build and file it in
  `inspect_notes.md` (the M1 pattern).

---

## 7. Phase G — Godot integration + visual QA loop

1. Import the GLB; wire pivots to the flight/control model; drive
   surfaces, gear, flaps, prop from data (§8) — never from hardcoded
   angles in scene code.
2. **Run the game** and capture multi-angle screenshots + video:
   front/rear/left/right/top/hero + close-ups per subsystem
   (the M1 Blender evidence set is the minimum; Godot evidence is
   additionally required — Blender-only QA is incomplete).
3. **Motion QA**: exercise **every pivot through its full range** in
   Godot (flap settings, gear transit, surface deflections, prop
   spin) and verify limits behave (gear/flap IAS fade or refusal,
   WEP thermal behaviour). Capture evidence of motion, not just
   static poses.
4. Compare against the reference pack; write a **defect log**
   (D1, D2, … with fix) in `inspect_notes.md` and append the milestone
   section to `docs/VISUAL_QA.md` (append-only; never edit another
   milestone's section).
5. Fix defects **in the build script** (named constants), rebuild,
   re-render, re-verify. Loop until every §5 row is *Verified*.
6. Evidence is versioned (`<vehicle>_vNN/`); never overwrite a prior
   version's evidence.

---

## 8. Phase D — Data and resources registration (no magic constants)

- Create/extend the vehicle's **data resource** (e.g. an
  `AircraftData` `.tres` instance of `scripts/flight/aircraft_data.gd`):
  clearly separate **locked WT fields** (mass, wing area, engine power,
  dimensions, limits — copied from WT Wiki, never "tuned") from
  **tunable model-form constants** (damping, derate shapes, fades),
  and mark reference-only WT stats as documentation, not physics inputs.
- **Weapons**: one `WeaponData` resource per gun/mount (calibre, rate
  of fire, ammo, belts) bound to the named muzzle nodes from §6.3.
  Gun count in data, geometry and WT page must be identical numbers.
- Shared tunables live in their existing homes (`PlayArea`,
  `FlightTuning`, `MapConfig`, …). Adding a vehicle must not require
  editing shared systems; if it does, that is a design defect to fix
  in the shared schema — with future vehicles/ships/missiles/groups
  in mind — not a per-vehicle hack.
- Before "done": grep-audit the vehicle code/data for magic numbers
  (bare numeric literals outside named constants/resources).

---

## 9. Phase S — Ship it (git, per milestone)

Commit at each milestone boundary — research pack, model v01, QA
fixes, data registration — with short conventional messages
(`feat:`, `fix:`, `docs:`), then push to `main` and verify with
`git status` / `git log`. Evidence folders are committed alongside
the work they prove. One milestone = one reviewable commit series;
do not sweep unrelated uncommitted work into a milestone commit.

---

## 10. Worked example — retroactive audit: I-16 Type 24 (M1)

Applying §5 to the shipped M1 model (`models/i16_type24.glb`,
`qa/evidence/blender/i16_type24_v01/`). This audit is documentation
only; the remodel is a follow-up milestone (§10.3).

### 10.1 What was researched and modelled correctly

| Item | Status | Evidence |
| --- | --- | --- |
| Dimensions 9.0 / 6.1 / 3.25 m (WT) | ✓ Researched, modelled, verified | `research_notes.md`; bbox 9.000/6.095/3.230, G4 PASS |
| Propeller Ø2.80 m symmetric + stepped spinner | ✓ | D1/D2 fixes; close-up renders |
| Cowl ring ≈ fuselage width, oil-cooler scoop, exhausts | ✓ | D3 fix; photos |
| Flaps L/R + ailerons L/R as separate pivots on hinge line | ✓ geometry + data | Pivots verified; flap angles/limits in `AircraftData` (10°/20°/35°, 395/363/260 km/h) |
| Elevator, rudder pivots | ✓ | Pivot printout |
| Main gear inward-retract pivots + doors; fixed tailwheel | ✓ geometry | D6; gear close-up. Data: `gear_limit_kmh=260`, transit 1.2 s |
| Cockpit aft station, open cockpit, windscreen, seat, panel, sight, headrest | ✓ | D5 fix; cockpit close-up |
| WEP | ✓ researched + data (no geometry expected) | `has_wep`, power factor 1.18, heat model in `AircraftData` |
| Markings (red stars), stepped tips | ✓ | 6-view sheet |

### 10.2 What was missed — the defect that motivates this pipeline

| Item | Status | Detail |
| --- | --- | --- |
| **Armament — machine guns** | ✗ **MISSING ENTIRELY** | WT Type 24 armament = **4 × 7.62 mm ShKAS** (2 synchronized in the cowling top, 2 in the wings; 3 100 rounds total, 1 800 rpm/gun). The current model has **no gun barrels, no receivers, no muzzle nodes at all** — a grep for `Gun/Barrel/Muzzle/ShKAS/Weapon` over `models/` and `scripts/` returns zero hits. The cockpit even has a gunsight post, but nothing for it to aim. Root cause: the M1 research captured dimensions/silhouette but never recorded the WT armament block, so the checklist row that would have caught it did not exist. |
| Lights / antennas / pitot | ? Not modelled; not recorded as researched | Must be checked against the reference pack in the fix milestone and either modelled (boxes) or marked `N/A` with reason. |
| Godot-side verification (hinge signs, gear/flap motion, limits) | Pending (M2-owned) | Blender pivots verified; in-game motion evidence still required by §7. |

### 10.3 Required fix steps (follow-up milestone, in order)

1. **Research addendum**: capture the WT Wiki armament block
   (`wiki.warthunder.com/unit/i-16_type24`, access date noted); add
   ≥10 reference photos showing gun stations (cowling pair, wing pair)
   to `qa/evidence/blender/i16_type24_v02/references/`; measure gun
   stations (x/z offsets, barrel protrusion) into named values in
   `research_notes.md`; settle lights/antenna/pitot rows the same way.
2. **Model fix in `build_i16.py`**: named constants for the four gun
   stations; barrel + receiver/blister boxes (boxes-only canon);
   named muzzle nodes (e.g. `GunCowlL/R`, `GunWingL/R`) parented to
   fuselage/fixed wing respectively; headless build must print the
   new nodes alongside the existing 10 pivots; bbox must stay in
   tolerance.
3. **Data**: `WeaponData` for the 7.62 mm ShKAS (ROF, ammo split per
   WT, belts) bound to the four muzzle nodes; no magic numbers (§8).
4. **Blender QA**: new versioned evidence (`i16_type24_v02/`) —
   front and cowl/wing close-ups must visibly show **four** barrels;
   update `inspect_notes.md` + defect log (D7: guns missing → fixed).
5. **Godot QA**: import, fire test from all four muzzles, screenshots/
   video appended to `docs/VISUAL_QA.md`; exercise gear/flap/WEP
   behaviour (§7.3) while there.
6. **Ship**: commit per milestone (`feat: add I-16 Type 24 ShKAS
   armament …`), push, verify `git log`/`git status`.

---

## 11. Anti-patterns (pipeline violations)

- Modelling from memory, from a single photo, or before Gate R.
- Inventing dimensions/performance numbers, or silently overriding WT.
- "Realistic" textures, smooth/curved prims, fine detail — off-canon.
- Merged moving surfaces (flap+aileron as one box), missing pivots,
  or pivots that exist only in Blender and were never driven in Godot.
- Guns counted in data but absent in geometry (or vice versa) — §10.
- Hand-editing the GLB instead of fixing the build script.
- Declaring "done" from Blender renders alone, without Godot evidence.
- Magic numbers in code/data; per-vehicle hacks in shared systems.
- Overwriting a previous version's QA evidence.

---

## Appendix A — `research_notes.md` template

```markdown
# <Vehicle> — research notes (vNN)
Date: <YYYY-MM-DD>. Dimensions source of truth = War Thunder Wiki
(<unit URL>, accessed <date>); photos/drawings are visual reference only.

## WT Wiki numbers used
span/length/height/area/mass/engine/power/speeds/limits/armament …

## Sources consulted (URLs + angles checked)
1. … (≥10 photo sets; list angles/distances covered)

## Video/motion observations (or "none viewable — inferred from …")

## Movable-element inventory (R4 table)

## Physical-property inventory (R5)

## Silhouette cues confirmed from photos

## Proportion/station values (R6, with sources)

## Checklist (§5) — researched column, item by item
```

## Appendix B — Completeness checklist template

Copy §5's table into the vehicle's `research_notes.md` (research
phase) and into `inspect_notes.md` (verification phase). Every row
ends as ✓ with an evidence path, or `N/A — <reason>`.

## Appendix C — Directory layout (normative)

```
docs/VEHICLE_PIPELINE.md          this document
docs/VISUAL_QA.md                 append-only QA log (per milestone)
models/<vehicle>.glb              exported model (build-script output)
models/blender/build_<vehicle>.py source of truth for the model
models/blender/<vehicle>.blend    Blender scene (build-script output)
qa/evidence/blender/<vehicle>_vNN/ research pack + QA evidence (versioned)
scripts/flight/aircraft_data.gd   AircraftData class (per-vehicle .tres instances)
                                  WeaponData / FlightTuning / PlayArea / MapConfig …
```

*Pipeline v1 — established after the M1 I-16 audit (§10), in which the
complete absence of the Type 24's four ShKAS machine guns demonstrated
why research completeness is gated before modelling, not hoped for after.*
