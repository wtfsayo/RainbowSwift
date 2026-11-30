# Incremental PanModal arithmetic

Run `./run.sh`. SHA-256 guards pin exact source excerpts from the Swift port and built RN Pod; source drift fails rather than silently validating a stale model. The Lean run uses the same guard. Z3 checks seven negated properties as `unsat` and prints one `sat` witness showing why the anchor invariant requires an initial-state assumption.

Coordinates: S is screen height adjusted to the sheet coordinate system; h is current height, L long height, M maximum height, o the port offset, r its retained resistance offset, and delta the increment of the recognizer's cumulative translation. Map RN y=S-h+o, resistanceY=S-h+r, anchor=S-M. Assume 0 ≤ h ≤ L ≤ M. The model mirrors both sources' initialization and each step, including zero delta, inverse resistance, forward resistance, and max(next,min(anchor,resistance)). It assumes corresponding initial states, resistance and increments; it does not prove that event admission, scroll arbitration, interruption handling, or gesture recognizers actually produce the same inputs in the apps.

`f` and `inv` are uninterpreted real functions representing asinh and sinh. The inverse equation f(inv(x))=x is instantiated at the inverse input used by the step. Equality proofs use congruence and in fact do not require oddness, monotonicity or the contraction bound: they hold for any shared functions, a stronger result. No transcendental library, full global inverse law, or correctness of sinh/asinh implementations is proved. Arithmetic is exact real arithmetic, not CGFloat rounding or overflow.

| Property | Method | Result |
|---|---|---|
| Initial resistance mapping | Z3, negation unsat | Proved for matching initial positions and long-form resistance |
| One port/RN incremental step | Z3, negation unsat | Proved for all mapped states and increments, including zero increment and resistance above the anchor |
| Clamp | Z3, negation unsat | Proved that a state at or below min(anchor,resistance) stays there |
| Anchor | Z3, negation unsat | Proved when current position and resistance are initially at or below anchor |
| Full-height resting sheet | Z3, negation unsat | Proved that h=L=M at rest cannot over-rise in a step |
| Release velocity | Z3, negation unsat | Proved identical including the upward-velocity clamp branch |
| Bottom coverage | Z3, negation unsat | Proved for extension height H ≥ M-h and over-rise ≤ M-h |
| Unconditional anchor bound | Z3 witness | Falsified for both: anchor=0, resistance=current=-1, delta=-1 gives step=-1. This is a mathematical input state, not a reachability claim. |

The port background is a screen-height rectangle below the sheet. Coverage assumes it is actually drawn and opaque, is not clipped by an ancestor, and H ≥ M-h; transparent backgrounds do not provide opaque coverage. A zero-delta callback leaves the current position unchanged, so clamp preservation needs a valid initial state. Both sources intentionally clamp to min(anchor,resistance), allowing positions above anchor when their retained resistance starts there. These checks do not prove snap targets, lifecycle, rendering, or full-app parity.
