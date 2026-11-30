# Tab geometry

Run `./run.sh` (Lean 4.36 core/Std, no network or Mathlib). The adjacent SMT source guard pins the actual Swift and RN source snippets; any changed line fails the run. `Parity.lean` models the two pinned formulas separately using integer numerators. For bar width `w/d`, coordinates are multiplied by positive `10*n*d`: no integer division or rounding is involved. Hence the theorems apply to every rational width (including every finite binary floating-point input in the absence of floating-point evaluation error), not just integer widths.

| Property | Method | Result |
|---|---|---|
| RN and port arithmetic formulas | Lean `simp` | Proved, when the RN device width and inset used by both formulas coincide with the port window width and inset |
| Equal extreme-index inner gaps, n=1…6 | Lean `omega` | Proved |
| Pill inside the padded region, n=1…5 | Lean `omega` | Proved for w/d > 8 and 0 ≤ i < n |
| Same, n=6 | Lean `decide` | Falsified: width 368, i=0 yields left edge -2, beyond even the bar's left edge (inner edge is 4) |

Both implementations use a fixed one-fifth pill, so the six-tab failure is shared, not a port/RN difference. Their currently constructed routes have at most five entries; the six-tab statement is hypothetical, not a claim that six routes are currently rendered. This model excludes spring overshoot, floating-point rounding, browser-expanded geometry, runtime width/inset disagreement, clipping, and actual UI rendering. The RN pill width derives from initial `DEVICE_WIDTH`, while tab width derives from `useDimensions`; equality assumes those widths agree.
