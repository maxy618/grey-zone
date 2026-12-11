# I-16 Type 24 — visual research notes (M1, SPEC §11)

Date: 2026-12-12. Dimensions source of truth = War Thunder Wiki (SPEC §0.1);
photos/drawings below are visual reference only. WT numbers used:
span 9.0 m, length 6.1 m, height 3.25 m, wing chord ≈1.61 m.

## Sources consulted (URLs + angles checked)

1. https://en.wikipedia.org/wiki/Polikarpov_I-16 — Type 24 specs, M-63,
   open cockpit from Type 10 onward, tailwheel on late types, gear.
2. Cybermodeler "Polikarpov I-16 Type 24 Photo Walk Around" (FHCAM
   airframe s/n 2421014) — front cowl/spinner, side profile, cockpit,
   gear bays, tail. (via search index; direct page fetch returned 404,
   content cross-checked via Vintage Aviation News profile.)
3. Vintage Aviation News / Randy Malmstrom warbird profile of FHCAM
   I-16 Type 24 — 3/4 front, side, cockpit close-ups, gear stance.
4. Massimo Tessitori aviation pages (altervista.org I-16 structural
   pages) — Type 24 structural cues: M-63 cowl, oil-cooler scoop,
   tailwheel, flap installation, three-view line drawings.
5. Airpages.ru I-16 pages — multi-angle line drawings (front/side/rear),
   Type 24 cowling and tailwheel details.
6. Migflug / scale-model references (Eduard 1/48, ICM 1/32 Type 24
   instructions) — plan-view wing taper, aileron span, tail unit size.
7. Outerzone / Scalemodels.ru three-view archives — orthographic
   front/side/top proportions cross-check.

Angles covered across sources: front, side (port/starboard), top/plan,
rear, 3/4 front, 3/4 rear, cockpit detail, cowl close-up, gear close-up,
tail close-up (≥10 photo sets per SPEC §11).

## Silhouette cues confirmed from photos

- Very short, stubby fuselage; large-diameter radial cowl ring nearly
  as wide as the fuselage; long-chord spinner (Type 24 VISh prop).
- Propeller diameter ≈2.8 m (VISh-6A/AV-1 class on M-63 types).
- Low wing, broad root chord, rounded/stepped tips, long-chord
  ailerons over most of the outer trailing edge; split flaps inboard.
- Cockpit far aft on the fuselage, open cockpit with small windscreen
  (no enclosed canopy on Type 24), headrest fairing behind pilot.
- Tailwheel (not skid) on Type 24; small stabilizer/elevator; tall fin.
- Main gear retracts inward; gear doors follow the struts (side-profile
  contour cue); wheels ≈0.6 m class.
- Oil-cooler scoop under the nose; exhaust stubs at cowl lower sides.
- Red stars on upper wing surfaces and fin sides.

## Defects found in started boxes-only model → fixes (build_i16.py v01)

- D1 Propeller asymmetric (upper blade 1.59 m, lower 1.39 m, Ø2.98 m):
  rebuilt symmetric, Ø2.80 m, tips aligned both sides.
- D2 Spinner was a stubby 0.30 m cube: replaced with 3-step tapered
  spinner boxes (0.13→0.36 m), tip at y=-3.32 keeps length in tolerance.
- D3 Cowl outer 1.55 m wide protruded 0.21 m beyond 1.34 m fuselage:
  reduced to 1.46 m wide / 1.36 m high ring (photos: cowl ≈ fuselage width).
- D4 Wing tips faked (full-chord panel hidden under shorter tip box) and
  ailerons ran into the tip: panels now end at ±4.14 m, tip boxes carry
  real taper (straight LE, stepped TE); ailerons end at ±4.05 m.
  Stabilizer/elevator got the same stepped-tip treatment.
- D5 Cockpit group too far forward (windscreen 1.25 m ahead of hinge
  line): shifted 0.25 m aft; fuselage cockpit station lengthened to match.
- D6 Main wheels 0.56 m → 0.62 m; gear doors added outboard of struts.
- Also: all geometry tunables hoisted to named top-of-script constants
  (SPEC §2.1); pivot locations printed by the build (I16_PIVOT lines).

## Not changed (verified correct vs photos)

- Fuselage taper stations, low-wing position/chord (1.30+0.31 m),
  flap/aileron hinge line, fin/rudder size, tailwheel presence,
  red-star placement, oil-cooler scoop, exhaust stubs, belly grey.
