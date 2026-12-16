--------------------------- MODULE FiberFinalize ---------------------------
(***************************************************************************)
(* A fiber F of Ruby thread T is suspended in Fiber.yield inside a block  *)
(* with an ensure clause. Then it is abandoned:                           *)
(*                                                                         *)
(*   rewind: T calls Enumerator#rewind, which calls F.__finalize__        *)
(*   gc    : F becomes unreachable and the JVM finalizer thread calls     *)
(*           ThreadFiber.finalize                                         *)
(*                                                                         *)
(* Both go through ThreadFiber.doFinalize: shut F's queue down, queue a   *)
(* kill on F's RubyThread (dieFromFinalizer) and interrupt it. F's Java   *)
(* thread wakes in FiberQueue.pop, takes the kill and unwinds through its *)
(* ensure clause, while T goes on running Ruby code.                      *)
(*                                                                         *)
(* CRuby's enumerator_rewind drops the fiber (e->fib = 0), and a fiber    *)
(* freed by GC never runs its ensure clauses.                             *)
(*                                                                         *)
(* Version "waits" is a possible fix for rewind: switch into F with the   *)
(* kill and wait for it, as Fiber#kill does (switchToRaise).              *)
(***************************************************************************)
CONSTANTS Scenario, Version

VARIABLES
    tpc,       \* T's root fiber
    fpc,       \* F's Java thread
    gpc,       \* JVM finalizer thread
    control,   \* ghost: "T" or "F", who has been handed control
    shut,      \* F's queue shut down
    killQ,     \* kill queued on F's RubyThread (pendingInterruptQueue)
    fint,      \* F's Java thread interrupted
    fq         \* F's queue slot holds a request

vars == <<tpc, fpc, gpc, control, shut, killQ, fint, fq>>

\* T runs Ruby code in these steps
TActive == {"work", "rewind", "after"}
\* F runs Ruby code (its ensure clause) in this step
FActive == {"ensure"}

TypeOK ==
    /\ tpc \in {"work", "rewind", "wait", "after", "done"}
    /\ fpc \in {"pop", "poll", "ensure", "dead"}
    /\ gpc \in {"idle", "finalize", "done"}
    /\ control \in {"T", "F"}
    /\ shut \in BOOLEAN /\ killQ \in BOOLEAN /\ fint \in BOOLEAN /\ fq \in BOOLEAN

Init ==
    /\ tpc = IF Scenario = "rewind" THEN "rewind" ELSE "work"
    /\ fpc = "pop"
    /\ gpc = IF Scenario = "gc" THEN "finalize" ELSE "idle"
    /\ control = "T"
    /\ shut = FALSE /\ killQ = FALSE /\ fint = FALSE /\ fq = FALSE

(* doFinalize: queue.shutdown(), thread.dieFromFinalizer(), thread.interrupt() *)
DoFinalize ==
    /\ shut' = TRUE
    /\ killQ' = TRUE
    /\ fint' = TRUE

-----------------------------------------------------------------------------
(* T *)

TRewind ==
    /\ tpc = "rewind"
    /\ IF Version = "waits"
         THEN \* switch in with the kill, like switchToRaise, and wait
              /\ fq' = TRUE
              /\ control' = "F"
              /\ tpc' = "wait"
              /\ UNCHANGED <<shut, killQ, fint>>
         ELSE /\ DoFinalize
              /\ tpc' = "after"
              /\ UNCHANGED <<fq, control>>
    /\ UNCHANGED <<fpc, gpc>>

(* back from F: it is dead and handed control back *)
TWait ==
    /\ tpc = "wait"
    /\ fpc = "dead"
    /\ control = "T"
    /\ tpc' = "after"
    /\ UNCHANGED <<fpc, gpc, control, shut, killQ, fint, fq>>

(* T's code after rewind, or just running while GC happens *)
TWork ==
    /\ tpc \in {"work", "after"}
    /\ tpc' = "done"
    /\ UNCHANGED <<fpc, gpc, control, shut, killQ, fint, fq>>

T == TRewind \/ TWait \/ TWork

(* JVM finalizer thread *)
G ==
    /\ gpc = "finalize"
    /\ DoFinalize
    /\ gpc' = "done"
    /\ UNCHANGED <<tpc, fpc, control, fq>>

-----------------------------------------------------------------------------
(* F's Java thread *)

(* FiberQueue.pop: InterruptedException when interrupted; if shut down,
   pollThreadEvents, which takes the queued kill. A request means control. *)
FPop ==
    /\ fpc = "pop"
    /\ \/ /\ fint
          /\ fint' = FALSE
          /\ fpc' = IF shut THEN "poll" ELSE "pop"
          /\ UNCHANGED fq
       \/ /\ ~fint
          /\ fq
          /\ fq' = FALSE
          /\ fpc' = "ensure"   \* the kill request: FiberKill unwinds
          /\ UNCHANGED fint
    /\ UNCHANGED <<tpc, gpc, control, shut, killQ>>

FPoll ==
    /\ fpc = "poll"
    /\ killQ
    /\ killQ' = FALSE
    /\ fpc' = "ensure"         \* ThreadKill unwinds
    /\ UNCHANGED <<tpc, gpc, control, shut, fint, fq>>

(* ensure clause done; when T is waiting for us, hand control back *)
FEnsure ==
    /\ fpc = "ensure"
    /\ fpc' = "dead"
    /\ control' = IF tpc = "wait" THEN "T" ELSE control
    /\ UNCHANGED <<tpc, gpc, shut, killQ, fint, fq>>

F == FPop \/ FPoll \/ FEnsure

-----------------------------------------------------------------------------
Done == tpc = "done" /\ fpc = "dead"

Next == T \/ G \/ F \/ (Done /\ UNCHANGED vars)

Spec == Init /\ [][Next]_vars /\ WF_vars(T) /\ WF_vars(G) /\ WF_vars(F)

(* Only one of T's fibers runs Ruby code at a time. *)
OneRunning ==
    /\ tpc \in TActive => control = "T"
    /\ fpc \in FActive => control = "F"

(* The abandoned fiber's Java thread ends. *)
ThreadEnds == <>(fpc = "dead")
=============================================================================
