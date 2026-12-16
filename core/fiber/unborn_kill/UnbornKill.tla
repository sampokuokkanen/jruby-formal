---------------------------- MODULE UnbornKill ----------------------------
(***************************************************************************)
(* Ruby thread T creates fiber F and resumes it. Another Ruby thread X    *)
(* calls F.kill while F is still unborn. ThreadFiber.kill skips the       *)
(* cross-thread check for an unborn fiber, and kills it by switching into *)
(* it, so X's root fiber and T's root fiber can both hand control to F.   *)
(*                                                                         *)
(* CRuby marks an unborn fiber terminated without running it, under the   *)
(* GVL, so either the kill or the resume wins cleanly.                    *)
(***************************************************************************)
CONSTANTS TResumes  \* TRUE: T resumes F as well; FALSE: only X kills it

Callers == {"T", "X"}
None == "None"

VARIABLES
    tpc, xpc, fpc,  \* steps of T's root fiber, X's root fiber, F's Java thread
    q,              \* FiberQueue slots: [F, T, X -> request or "none"]
    shut,           \* F's queue shut down
    started,        \* FiberData.started
    killed,         \* FiberData.killed
    prev,           \* FiberData.prev of F
    fthread,        \* ThreadFiber.thread of F is set (alive() needs it)
    tRunning,       \* T.runningFiberThread: "R" (null) or "F"
    tResult, xResult  \* what resume and kill ended with

vars == <<tpc, xpc, fpc, q, shut, started, killed, prev, fthread, tRunning,
          tResult, xResult>>

Queues == {"F", "T", "X"}
Results == {"none", "ok", "fiberError", "queueFull", "queueShut"}

TypeOK ==
    /\ q \in [Queues -> {"none", "start", "kill", "data"}]
    /\ shut \in BOOLEAN /\ started \in BOOLEAN /\ killed \in BOOLEAN
    /\ prev \in Callers \cup {None}
    /\ fthread \in BOOLEAN
    /\ tRunning \in {"R", "F"}
    /\ tResult \in Results /\ xResult \in Results

Init ==
    /\ tpc = IF TResumes THEN "resume" ELSE "done"
    /\ xpc = "kill"
    /\ fpc = "pop"
    /\ q = [x \in Queues |-> "none"]
    /\ shut = FALSE /\ started = FALSE /\ killed = FALSE
    /\ prev = None
    /\ fthread = TRUE
    /\ tRunning = "R"
    /\ tResult = "none" /\ xResult = "none"

Alive == fthread /\ ~shut

(* FiberQueue.push: getQueueSafe throws on a shut queue, offer fails on a full one *)
PushResult(g) ==
    IF g = "F" /\ shut THEN "queueShut"
    ELSE IF q[g] /= "none" THEN "queueFull"
    ELSE "ok"

-----------------------------------------------------------------------------
(* T: ThreadFiber.resume, checks then exchangeWithFiber *)
TResume ==
    /\ tpc = "resume"
    /\ IF ~Alive \/ prev /= None
         THEN /\ tResult' = "fiberError"   \* dead fiber called / double resume
              /\ tpc' = "done"
              /\ UNCHANGED <<prev>>
         ELSE /\ prev' = "T"
              /\ tpc' = "push"
              /\ UNCHANGED tResult
    /\ UNCHANGED <<xpc, fpc, q, shut, started, killed, fthread, tRunning, xResult>>

TPush ==
    /\ tpc = "push"
    /\ LET r == PushResult("F") IN
         IF r = "ok"
           THEN /\ q' = [q EXCEPT !["F"] = "start"]
                /\ tpc' = "wait"
                /\ UNCHANGED tResult
           ELSE /\ tResult' = r
                /\ tpc' = "done"
                /\ UNCHANGED q
    /\ UNCHANGED <<xpc, fpc, shut, started, killed, prev, fthread, tRunning, xResult>>

(* pop, then setRunningFiberThread(T): T's root has control again *)
TWait ==
    /\ tpc = "wait"
    /\ q["T"] /= "none"
    /\ q' = [q EXCEPT !["T"] = "none"]
    /\ tRunning' = "R"
    /\ tResult' = "ok"
    /\ tpc' = "done"
    /\ UNCHANGED <<xpc, fpc, shut, started, killed, prev, fthread, xResult>>

-----------------------------------------------------------------------------
(* X: ThreadFiber.kill on an unborn fiber. No cross-thread check. *)
XKill ==
    /\ xpc = "kill"
    /\ IF killed \/ ~Alive
         THEN /\ xResult' = "ok"   \* already killed or dead: nothing to do
              /\ xpc' = "done"
              /\ UNCHANGED <<killed, prev>>
         ELSE IF started
         THEN /\ xResult' = "fiberError"   \* fiber called across threads
              /\ xpc' = "done"
              /\ UNCHANGED <<killed, prev>>
         ELSE /\ killed' = TRUE
              /\ prev' = "X"
              /\ xpc' = "push"
              /\ UNCHANGED xResult
    /\ UNCHANGED <<tpc, fpc, q, shut, started, fthread, tRunning, tResult>>

XPush ==
    /\ xpc = "push"
    /\ LET r == PushResult("F") IN
         IF r = "ok"
           THEN /\ q' = [q EXCEPT !["F"] = "kill"]
                /\ xpc' = "wait"
                /\ UNCHANGED xResult
           ELSE /\ xResult' = r
                /\ xpc' = "done"
                /\ UNCHANGED q
    /\ UNCHANGED <<tpc, fpc, shut, started, killed, prev, fthread, tRunning, tResult>>

XWait ==
    /\ xpc = "wait"
    /\ q["X"] /= "none"
    /\ q' = [q EXCEPT !["X"] = "none"]
    /\ xResult' = "ok"
    /\ xpc' = "done"
    /\ UNCHANGED <<tpc, fpc, shut, started, killed, prev, fthread, tRunning, tResult>>

-----------------------------------------------------------------------------
(* F's Java thread: ThreadFiber.createThread *)
FPop ==
    /\ fpc = "pop"
    /\ q["F"] /= "none"
    /\ q' = [q EXCEPT !["F"] = "none"]
    /\ started' = TRUE
    /\ tRunning' = "F"   \* data.parent.setRunningFiberThread(rubyThread)
    /\ fpc' = IF q["F"] = "kill" THEN "shutdown" ELSE "run"
    /\ UNCHANGED <<tpc, xpc, shut, killed, prev, fthread, tResult, xResult>>

(* block ran: tf.thread = null before handing back *)
FRun ==
    /\ fpc = "run"
    /\ fthread' = FALSE
    /\ fpc' = "handBack"
    /\ UNCHANGED <<tpc, xpc, q, shut, started, killed, prev, tRunning, tResult, xResult>>

(* pushToReturnFiber(prev), then the finally shuts the queue down *)
FHandBack ==
    /\ fpc = "handBack"
    /\ IF prev /= None /\ q[prev] = "none"
         THEN q' = [q EXCEPT ![prev] = "data"]
         ELSE UNCHANGED q
    /\ shut' = TRUE
    /\ fpc' = "dead"
    /\ UNCHANGED <<tpc, xpc, started, killed, prev, fthread, tRunning, tResult, xResult>>

(* FiberKill: the inner finally shuts down and clears thread, then catch pushes nil *)
FShutdown ==
    /\ fpc = "shutdown"
    /\ shut' = TRUE
    /\ fthread' = FALSE
    /\ fpc' = "killedPush"
    /\ UNCHANGED <<tpc, xpc, q, started, killed, prev, tRunning, tResult, xResult>>

FKilledPush ==
    /\ fpc = "killedPush"
    /\ IF prev /= None /\ q[prev] = "none"
         THEN q' = [q EXCEPT ![prev] = "data"]
         ELSE UNCHANGED q
    /\ fpc' = "dead"
    /\ UNCHANGED <<tpc, xpc, shut, started, killed, prev, fthread, tRunning, tResult, xResult>>

T == TResume \/ TPush \/ TWait
X == XKill \/ XPush \/ XWait
F == FPop \/ FRun \/ FHandBack \/ FShutdown \/ FKilledPush

AllDone == tpc = "done" /\ xpc = "done" /\ fpc = "dead"

Next == T \/ X \/ F \/ (AllDone /\ UNCHANGED vars)

Spec == Init /\ [][Next]_vars /\ WF_vars(T) /\ WF_vars(X) /\ WF_vars(F)

-----------------------------------------------------------------------------
(* Neither caller fails with a queue error. *)
NoQueueError == {tResult, xResult} \cap {"queueFull", "queueShut"} = {}

(* Both callers return. *)
BothReturn == <>(tpc = "done" /\ xpc = "done")

(* Once T is back to running its root fiber, fiber-local lookups on T go to
   the root fiber, not to the dead F. *)
TRunsItself == (fpc = "dead" /\ tpc = "done") => tRunning = "R"
=============================================================================
