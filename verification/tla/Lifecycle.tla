-------------------------- MODULE Lifecycle --------------------------
EXTENDS Naturals, Sequences, FiniteSets, TLC, SourceFacts
VARIABLE s
vars == <<s>>
Routes == {"A", "B", "C"}
Sources == {"body", "status", "backdrop"}
Indices(seq, x) == {i \in 1..Len(seq): seq[i] = x}
LastIndex(seq, x) == CHOOSE i \in Indices(seq,x): \A j \in Indices(seq,x): i >= j
Navigate(seq,x) == IF Indices(seq,x) = {} THEN Append(seq,x)
                   ELSE SubSeq(seq,1,LastIndex(seq,x))
Init == s = [stack |-> <<>>, closing |-> FALSE, old |-> "none", nested |-> FALSE,
  offset |-> "zero", drag |-> "none", expanded |-> FALSE,
  allowed |-> TRUE, disabled |-> FALSE, staleDriven |-> FALSE]
Present(x) == /\ x \in Routes /\ (Len(s.stack) < 3 \/ Indices(s.stack,x) # {})
 /\ s' = [s EXCEPT !.stack = Navigate(@,x), !.nested = FALSE,
           !.drag = "none", !.offset = "zero"]
Dismiss == /\ Len(s.stack) > 0 /\ ~s.closing
 /\ s' = [s EXCEPT !.old = s.stack[Len(s.stack)], !.closing = TRUE,
       !.stack = SubSeq(@,1,Len(@)-1), !.nested = FALSE,
       !.drag = "none", !.offset = "zero"]
Complete == /\ s.closing /\ s' = [s EXCEPT !.closing = FALSE, !.old = "none"]
Nest == /\ Len(s.stack) > 0 /\ ~s.nested
 /\ s' = [s EXCEPT !.nested = TRUE, !.drag = "none", !.offset = "zero"]
CloseNested == /\ s.nested /\ s' = [s EXCEPT !.nested = FALSE]
Flags(a,d) == s' = [s EXCEPT !.allowed = a, !.disabled = d,
                     !.offset = IF ~a \/ d THEN "zero" ELSE @]
Begin(src,sign) == /\ Len(s.stack) > 0 /\ ~s.nested /\ s.allowed /\ ~s.disabled /\ s.drag = "none"
 /\ s' = [s EXCEPT !.drag = src, !.offset = sign]
End == /\ s.drag # "none" /\ UpdatedGestureKernel
 /\ s' = [s EXCEPT !.drag = "none", !.offset = "zero",
                     !.expanded = IF s.offset = "up" THEN TRUE ELSE @]
Stale == /\ (s.nested \/ (s.closing /\ Len(s.stack) > 0))
 /\ ~HasTopmostGuard /\ s' = [s EXCEPT !.staleDriven = TRUE]
Next == (\E x \in Routes: Present(x)) \/ Dismiss \/ Complete \/ Nest \/ CloseNested
 \/ (\E a,d \in BOOLEAN: Flags(a,d))
 \/ (\E src \in Sources, sign \in {"up","down"}: Begin(src,sign)) \/ End \/ Stale
Spec == Init /\ [][Next]_vars /\ WF_vars(Complete) /\ WF_vars(End)
TypeOK == /\ Len(s.stack) <= 3 /\ s.drag \in Sources \cup {"none"}
NoStaleRecognizer == ~s.staleDriven
DragRest == (s.drag # "none") ~> (s.drag = "none")
DismissCompletes == s.closing ~> ~s.closing
=============================================================================
