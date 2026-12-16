----------------------------- MODULE FiberKill -----------------------------
(***************************************************************************)
(* Fiber#kill as ThreadFiber.kill does it, in two scenarios:              *)
(*                                                                         *)
(*   fromChild: Root resumes P, P resumes C, C calls P.kill.               *)
(*   suspended: Root resumes P, P yields, Root calls P.kill.               *)
(*                                                                         *)
(* Each fiber runs on its own Java thread and waits in FiberQueue.pop     *)
(* until another fiber pushes to its queue. Control passes with the push. *)
(* The ghost variable `control` tracks who should be running.            *)
(*                                                                         *)
(* Version selects the kill code:                                         *)
(*   "current"   : forward to resumingFiber, else switchToRaise and wait  *)
(*   "noForward" : before b227af95e9, push FiberKill onto the target      *)
(*   "noWait"    : before cc4e478710, push FiberKill and return at once   *)
(***************************************************************************)
CONSTANTS Scenario, Version

Fibers == {"Root", "P", "C"}
None == "None"
Msgs == {"none", "start", "data", "raise", "kill"}

VARIABLES
    pc,        \* step of each fiber
    q,         \* FiberQueue slot of each fiber
    control,   \* ghost: the fiber that has been handed control
    prev,      \* FiberData.prev: who resumed us
    resuming,  \* FiberData.resumingFiber: who we are resuming
    killed,    \* FiberData.killed
    rootGot,   \* what Root's last switch returned
    badPush    \* ghost: a push found a full slot or a dead fiber

vars == <<pc, q, control, prev, resuming, killed, rootGot, badPush>>

Dead(f) == pc[f] = "dead"

\* steps where a fiber runs Ruby code (not waiting, not finished)
Waiting == {"created", "waitP", "waitC", "waitY", "waitKill", "dead", "done"}
Active(f) == pc[f] \notin Waiting

TypeOK ==
    /\ q \in [Fibers -> Msgs]
    /\ control \in Fibers
    /\ prev \in [Fibers -> Fibers \cup {None}]
    /\ resuming \in [Fibers -> Fibers \cup {None}]
    /\ killed \in [Fibers -> BOOLEAN]
    /\ rootGot \in Msgs
    /\ badPush \in BOOLEAN

Init ==
    /\ pc = [f \in Fibers |-> IF f = "Root" THEN "resumeP" ELSE "created"]
    /\ q = [f \in Fibers |-> "none"]
    /\ control = "Root"
    /\ prev = [f \in Fibers |-> None]
    /\ resuming = [f \in Fibers |-> None]
    /\ killed = [f \in Fibers |-> FALSE]
    /\ rootGot = "none"
    /\ badPush = FALSE

Goto(f, s) == pc' = [pc EXCEPT ![f] = s]

(* FiberQueue.push. A full slot is "fiber queue full", a dead fiber's queue
   is "queue shut down". *)
PushQ(g, m) ==
    IF q[g] /= "none" \/ Dead(g)
      THEN /\ badPush' = TRUE
           /\ UNCHANGED q
      ELSE /\ q' = [q EXCEPT ![g] = m]
           /\ UNCHANGED badPush

(* exchangeWithFiber: push to g and wait; g now has control *)
Switch(g, m) == PushQ(g, m) /\ control' = g

(* pushToReturnFiber when the fiber ends. This model has no transfers, so the
   return fiber is prev, or nobody. *)
EndFiber(f, m) ==
    /\ IF prev[f] /= None
         THEN Switch(prev[f], m)
         ELSE UNCHANGED <<q, control, badPush>>
    /\ Goto(f, "dead")

(* Take the request in our slot. *)
Take(f) == q[f] /= "none" /\ q' = [q EXCEPT ![f] = "none"]

-----------------------------------------------------------------------------
(* Root *)

RootResumeP ==
    /\ pc["Root"] = "resumeP"
    /\ Switch("P", "start")
    /\ prev' = [prev EXCEPT !["P"] = "Root"]
    /\ resuming' = [resuming EXCEPT !["Root"] = "P"]
    /\ Goto("Root", "waitP")
    /\ UNCHANGED <<killed, rootGot>>

(* back from P: resume's finally clears both links *)
RootWaitP ==
    /\ pc["Root"] = "waitP"
    /\ Take("Root")
    /\ rootGot' = q["Root"]
    /\ prev' = [prev EXCEPT !["P"] = None]
    /\ resuming' = [resuming EXCEPT !["Root"] = None]
    /\ Goto("Root", IF Scenario = "suspended" THEN "killP" ELSE "done")
    /\ UNCHANGED <<control, killed, badPush>>

(* Root calls P.kill on a P suspended in Fiber.yield *)
RootKillP ==
    /\ pc["Root"] = "killP"
    /\ killed' = [killed EXCEPT !["P"] = TRUE]
    /\ IF Version = "noWait"
         THEN /\ PushQ("P", "kill")
              /\ Goto("Root", "afterKill")
              /\ UNCHANGED <<control, prev, resuming>>
         ELSE \* switchToRaise: P is yielding, so resume it with the kill
              /\ Switch("P", "kill")
              /\ prev' = [prev EXCEPT !["P"] = "Root"]
              /\ resuming' = [resuming EXCEPT !["Root"] = "P"]
              /\ Goto("Root", "waitKill")
    /\ UNCHANGED rootGot

RootWaitKill ==
    /\ pc["Root"] = "waitKill"
    /\ Take("Root")
    /\ rootGot' = q["Root"]
    /\ prev' = [prev EXCEPT !["P"] = None]
    /\ resuming' = [resuming EXCEPT !["Root"] = None]
    /\ Goto("Root", "afterKill")
    /\ UNCHANGED <<control, killed, badPush>>

RootAfterKill ==
    /\ pc["Root"] = "afterKill"
    /\ Goto("Root", "done")
    /\ UNCHANGED <<q, control, prev, resuming, killed, rootGot, badPush>>

Root == RootResumeP \/ RootWaitP \/ RootKillP \/ RootWaitKill \/ RootAfterKill

-----------------------------------------------------------------------------
(* P *)

PStart ==
    /\ pc["P"] = "created"
    /\ Take("P")
    /\ Goto("P", IF Scenario = "fromChild" THEN "resumeC" ELSE "yield")
    /\ UNCHANGED <<control, prev, resuming, killed, rootGot, badPush>>

PResumeC ==
    /\ pc["P"] = "resumeC"
    /\ Switch("C", "start")
    /\ prev' = [prev EXCEPT !["C"] = "P"]
    /\ resuming' = [resuming EXCEPT !["P"] = "C"]
    /\ Goto("P", "waitC")
    /\ UNCHANGED <<killed, rootGot>>

(* exchangeWithFiber: a FiberKill request raises it; otherwise the killed check
   after pop does; a RAISE result raises in P *)
AfterWait(f, m) ==
    IF m = "kill" \/ killed[f] THEN "ensureKilled"
    ELSE IF m = "raise" THEN "ensureRaise"
    ELSE "finish"

PWaitC ==
    /\ pc["P"] = "waitC"
    /\ Take("P")
    /\ prev' = [prev EXCEPT !["C"] = None]
    /\ resuming' = [resuming EXCEPT !["P"] = None]
    /\ Goto("P", AfterWait("P", q["P"]))
    /\ UNCHANGED <<control, killed, rootGot, badPush>>

PYield ==
    /\ pc["P"] = "yield"
    /\ Switch(prev["P"], "data")
    /\ Goto("P", "waitY")
    /\ UNCHANGED <<prev, resuming, killed, rootGot>>

PWaitY ==
    /\ pc["P"] = "waitY"
    /\ Take("P")
    /\ Goto("P", AfterWait("P", q["P"]))
    /\ UNCHANGED <<control, prev, resuming, killed, rootGot, badPush>>

(* FiberKill unwinds through ensure, then createThread pushes nil *)
PEnsureKilled ==
    /\ pc["P"] = "ensureKilled"
    /\ EndFiber("P", "data")
    /\ UNCHANGED <<prev, resuming, killed, rootGot>>

PEnsureRaise ==
    /\ pc["P"] = "ensureRaise"
    /\ EndFiber("P", "raise")
    /\ UNCHANGED <<prev, resuming, killed, rootGot>>

PFinish ==
    /\ pc["P"] = "finish"
    /\ EndFiber("P", "data")
    /\ UNCHANGED <<prev, resuming, killed, rootGot>>

PSteps == PStart \/ PResumeC \/ PWaitC \/ PYield \/ PWaitY
          \/ PEnsureKilled \/ PEnsureRaise \/ PFinish

-----------------------------------------------------------------------------
(* C *)

CStart ==
    /\ pc["C"] = "created"
    /\ Take("C")
    /\ Goto("C", "killP")
    /\ UNCHANGED <<control, prev, resuming, killed, rootGot, badPush>>

(* C calls P.kill while P is resuming C *)
CKillP ==
    /\ pc["C"] = "killP"
    /\ killed' = [killed EXCEPT !["P"] = TRUE]
    /\ IF Version = "noForward"
         THEN /\ PushQ("P", "kill")
              /\ Goto("C", "finish")
         ELSE \* forwarded to P.resumingFiber, which is C itself: RuntimeError here,
              \* which C may rescue and go on
              /\ \/ Goto("C", "ensureRaise")
                 \/ Goto("C", "finish")
              /\ UNCHANGED <<q, badPush>>
    /\ UNCHANGED <<control, prev, resuming, rootGot>>

CEnsureRaise ==
    /\ pc["C"] = "ensureRaise"
    /\ EndFiber("C", "raise")
    /\ UNCHANGED <<prev, resuming, killed, rootGot>>

CFinish ==
    /\ pc["C"] = "finish"
    /\ EndFiber("C", "data")
    /\ UNCHANGED <<prev, resuming, killed, rootGot>>

CSteps == CStart \/ CKillP \/ CEnsureRaise \/ CFinish

-----------------------------------------------------------------------------
Done == pc["Root"] = "done"

Next == Root \/ PSteps \/ CSteps \/ (Done /\ UNCHANGED vars)

Spec == Init /\ [][Next]_vars /\ WF_vars(Root) /\ WF_vars(PSteps) /\ WF_vars(CSteps)

(* Only the fiber that has control runs Ruby code. *)
OneRunning == \A f \in Fibers : Active(f) => control = f

(* No push finds a full slot or a dead fiber. *)
PushesFit == ~badPush

(* Fiber#kill returns after the killed fiber is dead (MRI: fiber_raise switches in). *)
KillWaits == pc["Root"] = "afterKill" => Dead("P")

(* A killed P ends quietly: Root's resume returns nil, not an exception. *)
KilledQuietly == (Scenario = "fromChild" /\ Done) => rootGot = "data"

(* Root finishes and the killed fiber dies. *)
Terminates == <>(Done /\ Dead("P"))
=============================================================================
