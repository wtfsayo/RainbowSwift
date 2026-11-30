---------------------------- MODULE Identity ----------------------------
EXTENDS Sequences, IdentityFacts
VARIABLES port, rn, phase
vars == <<port, rn, phase>>
Init == /\ port = <<>> /\ rn = <<>> /\ phase = 0
Profile == /\ phase = 0 /\ phase' = 1
 /\ port' = <<"PROFILE_SHEET">> /\ rn' = <<"PROFILE_SHEET">>
Preview == /\ phase = 1 /\ phase' = 2
 /\ port' = (IF ProfileIDsCollide THEN <<"PROFILE_PREVIEW_SHEET">> ELSE Append(port, "PROFILE_PREVIEW_SHEET"))
 /\ rn' = Append(rn, "PROFILE_PREVIEW_SHEET")
Next == Profile \/ Preview
Spec == Init /\ [][Next]_vars
EqualStack == port = rn
=============================================================================
