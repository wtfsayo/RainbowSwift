---------------------------- MODULE Product ----------------------------
EXTENDS Naturals, Sequences, FiniteSets, TLC, SourceFacts
CONSTANT Routes, MaxSteps, MaxDepth
VARIABLES port, rn, steps
vars == <<port, rn, steps>>
Init == /\ port = <<>> /\ rn = <<>> /\ steps = 0
Indices(seq, x) == {i \in 1..Len(seq) : seq[i] = x}
LastIndex(seq, x) == CHOOSE i \in Indices(seq, x): \A j \in Indices(seq, x): i >= j
\* No route has an RN getId function or a supplied navigation key in this model.
PortNavigate(seq, x) == IF Indices(seq, x) = {} THEN Append(seq, x)
                        ELSE SubSeq(seq, 1, LastIndex(seq, x))
RNNavigate(seq, x) == IF Indices(seq, x) = {} THEN Append(seq, x)
                      ELSE SubSeq(seq, 1, LastIndex(seq, x))
Replace(seq, x) == Append(SubSeq(seq, 1, Len(seq)-1), x)
Back(seq) == SubSeq(seq, 1, Len(seq)-1)
Navigate(x) == /\ steps < MaxSteps /\ x \in Routes
 /\ (Len(port) < MaxDepth \/ Indices(port, x) # {})
 /\ port' = PortNavigate(port, x) /\ rn' = RNNavigate(rn, x) /\ steps' = steps + 1
\* REPLACE is only compared while a modal is focused; RN otherwise replaces its base route.
ReplaceTop(x) == /\ steps < MaxSteps /\ x \in Routes /\ Len(port) > 0 /\ Len(rn) > 0
 /\ port' = Replace(port, x) /\ rn' = Replace(rn, x) /\ steps' = steps + 1
GoBack == /\ steps < MaxSteps /\ Len(port) > 0 /\ Len(rn) > 0
 /\ port' = Back(port) /\ rn' = Back(rn) /\ steps' = steps + 1
Clear == /\ steps < MaxSteps /\ Len(port) > 0
 /\ port' = <<>> /\ rn' = <<>> /\ steps' = steps + 1
Next == (\E x \in Routes: Navigate(x) \/ ReplaceTop(x)) \/ GoBack \/ Clear
Spec == Init /\ [][Next]_vars
EqualStack == port = rn
=============================================================================