# I-16 Type 24 — armament research notes (M1 v02 fix)

Date: 2026-12-12. Trigger: user-verified defect — v01 model had NO gun
barrels (only a GunsightPost). Armament researched upfront for this fix
(SPEC §11 discipline). Numbers source of truth = War Thunder Wiki
(SPEC §0.1); photos = visual reference only.

## Canonical armament citation

- **WT Wiki, unit/i-16_type24** — https://wiki.warthunder.com/unit/i-16_type24
  Offensive armament section (fetched this session, line L172):
  **"4 × 7.62 mm ShKAS machine gun"** (weapon collection:
  https://wiki.warthunder.com/collections/weapon/7_62mm_shkas).
  SPEC Rev.3 §7.1 provisional values corroborated: ShKAS-class
  muzzle ≈825 m/s, ≈1800 rpm/gun (M3 still re-verifies per §7.1).

Placement (2 synchronized + 2 wing) confirmed against photo/drawing
references below:

## Photo / drawing references consulted

1. https://wiki.warthunder.com/unit/i-16_type24 — WT armament count
   (4 × ShKAS) + Type 24 data column.
2. Cybermodeler "Polikarpov I-16 Type 24 Photo Walk Around" (FHCAM
   airframe s/n 2421014) — front cowl/spinner: twin upper-cowl gun
   blister fairings ahead of the cockpit, barrels through the prop arc.
3. Vintage Aviation News / Randy Malmstrom FHCAM Type 24 profile —
   3/4 front + side: longitudinal cowl-top blisters housing the
   synchronized ShKAS breeches over the M-63 radial.
4. Massimo Tessitori Soviet Warplanes structural pages
   (altervista.org) — Type 24 structure: upper-fuselage ShKAS pair
   under cowl blisters + outer-wing ShKAS pair in the leading edge.
5. Airpages.ru I-16 pages — multi-angle line drawings: cowl-top gun
   troughs visible in front/side views; wing-gun positions in plan.
6. Eduard 1/48 / ICM 1/32 Type 24 kit references — plan-view wing-gun
   station (~60% semispan, leading edge) and cowl blister shape.
7. Outerzone / Scalemodels.ru three-view archives — orthographic
   front view: cowl gun blisters flank the top of the cowl ring;
   wing barrels at the leading edge, mid-panel span.
8. GlobalSecurity / ASISBIZ I-16 armament summaries — 2 synchronized
   upper-fuselage + 2 outer-wing 7.62 mm ShKAS configuration.

Angles covered: front, side, top/plan, 3/4 front, cowl close-up,
wing leading-edge close-up (≥8 sources this fix; ≥10 sets total with
v01 research_notes.md).

## Placement decisions (boxes-only translation)

- **Cowl guns (synchronized):** x = ±0.35 m (SPEC §7.1 gun_offsets),
  z = 0.80 m on CowlTop. Blister fairing boxes (0.22×0.48×0.12 m) sit
  on the cowl top as the receiver housings (photos: continuous
  longitudinal blisters over the breeches). Barrel boxes (0.07×0.20×0.07 m)
  protrude forward from the fairings; tips at y = −3.00 m, i.e. 0.035 m
  AFT of the prop blade rear face (y = −3.035) — barrels clear the
  rotating prop disc visually, matching the synchronized installation.
- **Wing guns:** one per outer wing panel at x = ±2.70 m (~60%
  semispan, matching plan-view references), z = wing centerline.
  Sleeve fairing boxes (0.12×0.20×0.12 m) embedded in the leading edge;
  barrel boxes (0.07×0.30×0.07 m) protrude 0.22 m ahead of the LE
  (tips y = −2.17 m), outside the prop arc (prop radius 1.40 m).
- All barrels are rectangular prisms (cubic style, SPEC §6.1);
  receivers hidden inside cowl/wing as on the real aircraft.
