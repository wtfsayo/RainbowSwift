# Bounded router and lifecycle verification

Run `./run.sh`. It extracts port methods at run time, checks source pins, compiles standalone Swift, executes RN's installed `@react-navigation/routers` StackRouter, and runs TLC. The current run exits **0** and took under three seconds. Source drift exits nonzero until the affected model and pins are reviewed.

| Property | Method | Result |
| --- | --- | --- |
| Navigate, navigate-to-existing, replace, back, dismiss-all for three distinct generic IDs; sequences up to four actions | Extracted Swift router methods vs installed RN StackRouter | Held over 1,351 sequences total, including 11 mapped parent→child→back examples, handoff examples, and a notification example |
| Generic modal stack equivalence | TLC, max 4 actions/depth, 3 IDs | Held over 70 distinct states |
| Abstract stack/drag lifecycle | TLC, weak fairness for drag end and dismissal completion | Safety and the two modeled liveness properties held over 3,152 states |
| Profile then Swap notification navigation | TLC and extracted router methods | Held over 3 TLC states |
| Profile then profile-preview route identity | Extracted actual `Sheet` enum and `navigate` vs installed RN StackRouter; TLC | Held over 3 TLC states; both stacks retain profile and preview |

The earlier profile identity counterexample was fixed: `AppRouter.swift:74-75` now gives `ProfileSheet` and `ProfilePreviewSheet` distinct route IDs. `identity.py` compiles the actual `Sheet` enum and `navigate` function and executes RN StackRouter for the concrete `PROFILE_SHEET` → `PROFILE_PREVIEW_SHEET` path. Its result also drives `Identity.tla`; this remains a regression gate. Marketing notifications dispatch their route directly (`App/NotificationRouting.swift:137-140`), matching the RN dispatch pattern.

The earlier generic asset→Swap counterexample was withdrawn: that Swap is locally nested, and the user reported that both apps return to the asset after dismissal. See `REPLACEMENT_SITES.md` for the classified concrete call sites and RN counterparts.

## Coverage and assumptions

`compare.py` extracts `navigate`, `replace`, `sheet(at:)`, `dismissSheet`, `dismissTop`, and `dismissAll` verbatim from the Swift source. Its small synthetic `Sheet` enum gives every generic route a unique ID, wallet permissions always succeed, and notification overlays are absent. It tests every enabled navigate/replace/back/dismiss-all sequence up to four actions over three IDs, including navigation back to existing IDs and replace-created duplicate IDs. It compares every intermediate route stack with the installed RN StackRouter. RN has a permanent underlying base route; a replace/back with no presented modal is excluded rather than equated with replacing RN's base. Route parameters and RN `getId`/key-targeted actions are excluded. The synthetic identity abstraction is why the separate real-enum profile gate is necessary; it does not exhaustively check every other route's identity.

The 11 mapped call-site traces collapse local presentations to their outer root parent. They do **not** prove behavior of intermediate local sheets (such as Airdrops→claim→asset→cash), SwiftUI recursive-host timing, per-sheet gesture recognizers, scroll ownership, or UIKit presentation. Explicit goBack-then-navigate and replace handoffs are represented only by examples; wallet-error Restore versus RN AddWallet has different destination names and is not claimed equivalent.

`Product.tla` is a manually written finite abstraction of the stack operations; the executable differential is the independent source-backed check. `Lifecycle.tla` abstracts a recursive stack to three route IDs plus one local child, signs of drag offset, drag source, flags, and a single in-flight close. It does not model velocity thresholds, platform animation/callback interleavings, notification queue/generation, exact `canDismiss`, tap/button availability, or the two-expanded-asset scroll freeze. The stale-recognizer property relies on a source-derived topmost-guard fact and is not a proof of queued callback behavior. Fairness assumes enabled internal completion steps eventually occur. Source hashes catch any drift but are not a refinement proof.
