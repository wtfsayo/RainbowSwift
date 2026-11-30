------------------------- MODULE Notification -------------------------
EXTENDS Naturals, Sequences, SourceFacts
VARIABLES port, rn, phase
vars == <<port, rn, phase>>
Init == /\ port = <<>> /\ rn = <<>> /\ phase = 0
OpenProfile == /\ phase = 0 /\ phase' = 1
 /\ port' = <<"profile">> /\ rn' = <<"profile">>
MarketingSwap == /\ phase = 1 /\ phase' = 2 /\ NotificationNavigatesDirectly
 /\ port' = Append(port, "swap") /\ rn' = Append(rn, "swap")
Next == OpenProfile \/ MarketingSwap
Spec == Init /\ [][Next]_vars
EqualStack == port = rn
=============================================================================
