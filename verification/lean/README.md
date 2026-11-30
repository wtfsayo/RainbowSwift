# Tab geometry

Run `./run.sh` (Lean 4.36 core/Std, no network or Mathlib). The adjacent SMT source guard pins the Swift and RN source snippets; changed lines fail the run. The model has two independent bar widths after subtracting the common horizontal insets: initial width Wi for the bar and pill, and current width Wc for tab positions. Widths are rational numerators wi/d and wc/d; coordinates are multiplied by positive 10*n*d, with no integer division or rounding.

| Property | Method | Result |
|---|---|---|
| RN and port arithmetic formulas | Lean `simp`/`omega` | Proved for any initial and current widths, provided both apps receive matching widths and inset |
| Equal extreme-index inner gaps, n=1…6 | Lean `omega` | Proved when Wi=Wc |
| Extreme gap difference, n=1…6 | Lean `omega` | Proved: left gap minus right gap = Wc−Wi, even when widths differ |
| Pill inside padded region, n=1…5 | Lean `omega` | Proved when Wi=Wc>8 and 0 ≤ i < n |
| Same, n=6 | Lean `decide` | Falsified: Wi=Wc=368, i=0 yields left edge −2, beyond even the bar's left edge |
| Containment when widths differ | Lean `decide` | Not guaranteed: n=5, Wi=368, Wc=100, i=0 yields left edge −22.8 |

Both implementations use a fixed one-fifth pill, so the counterexamples are shared, not port/RN differences. Their currently constructed routes have at most five entries; six is hypothetical. `initialWidth` and the RN module snapshot need not be sampled at exactly the same time, and inset snapshots likewise need not agree; the equality proof assumes equal captured and live inputs. The model excludes spring overshoot, floating-point rounding, browser-expanded geometry, clipping, and actual UI rendering.
