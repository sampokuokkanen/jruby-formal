--------------------------- MODULE FiberInterrupt ---------------------------
(***************************************************************************)
(* Thread#raise into a Ruby thread T whose root fiber R and child fiber F *)
(* keep switching (R resumes F, F yields back), as JRuby does it after    *)
(* 03483f8bf4 "Only the running fiber takes a thread's interrupts".       *)
(*                                                                         *)
(* Each fiber runs on its own Java thread. R runs on T's own RubyThread,   *)
(* F on a RubyThread of its own. They hand control over through FiberQueue *)
(* (one slot each). Thread#raise queues on T. Only the fiber holding       *)
(* control may take it.                                                    *)
(*                                                                         *)
(* A fiber that takes the raise rescues it and keeps switching, so the     *)
(* loop runs forever and liveness can be checked.                          *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS
    N,         \* number of Thread#raise calls
    PopPolls   \* mutation: waiting in FiberQueue.pop polls T's interrupts

Fibers == {"R", "F"}
Other(f) == IF f = "R" THEN "F" ELSE "R"

VARIABLES
    pc,        \* per fiber, see Steps
    ret,       \* per fiber: where a checkpoint poll returns to
    q,         \* FiberQueue slot of each fiber holds a request
    running,   \* T.runningFiberThread (null means R)
    control,   \* ghost: which fiber has been handed control
    flagT,     \* T.interruptFlag pending bit
    flagF,     \* F's own interruptFlag pending bit
    jint,      \* Java interrupt status of each fiber's Java thread
    pendEv,    \* ThreadContext.pendingEvents of each fiber's context (R uses T's)
    pending,   \* T.pendingInterruptQueue size
    taken,     \* raises taken, per fiber
    bad,       \* ghost: a raise was taken by a fiber without control
    xpc, xr, xub, sent  \* raiser thread: step, running() it read, unblockFunc it read, raises sent

vars == <<pc, ret, q, running, control, flagT, flagF, jint, pendEv, pending,
          taken, bad, xpc, xr, xub, sent>>

Steps == {"work", "push", "prePoll", "pop", "setRun", "poll",
          "pollOwn", "ownerRead", "ownerPoll"}

\* steps a fiber only runs while it has control
Active == {"work", "push", "setRun", "poll", "pollOwn", "ownerRead", "ownerPoll"}

\* executeTaskUnchecked (or executeTask in the mutation) has set unblockFunc
Unblocked(f) == pc[f] \in {"prePoll", "pop"}

TypeOK ==
    /\ pc \in [Fibers -> Steps]
    /\ ret \in [Fibers -> Steps]
    /\ q \in [Fibers -> BOOLEAN]
    /\ running \in Fibers
    /\ control \in Fibers
    /\ flagT \in BOOLEAN
    /\ flagF \in BOOLEAN
    /\ jint \in [Fibers -> BOOLEAN]
    /\ pendEv \in [Fibers -> BOOLEAN]
    /\ pending \in 0..N
    /\ taken \in [Fibers -> 0..N]
    /\ bad \in BOOLEAN
    /\ xpc \in {"enq", "flag", "readRun", "fInt", "readUnblock", "wake", "ev", "done"}
    /\ xr \in Fibers
    /\ xub \in BOOLEAN
    /\ sent \in 0..N

Init ==
    /\ pc = [f \in Fibers |-> IF f = "R" THEN "work" ELSE "pop"]
    /\ ret = [f \in Fibers |-> "work"]
    /\ q = [f \in Fibers |-> FALSE]
    /\ running = "R"
    /\ control = "R"
    /\ flagT = FALSE
    /\ flagF = FALSE
    /\ jint = [f \in Fibers |-> FALSE]
    /\ pendEv = [f \in Fibers |-> FALSE]
    /\ pending = 0
    /\ taken = [f \in Fibers |-> 0]
    /\ bad = FALSE
    /\ xpc = IF N > 0 THEN "enq" ELSE "done"
    /\ xr = "R"
    /\ xub = FALSE
    /\ sent = 0

Goto(f, s) == pc' = [pc EXCEPT ![f] = s]

(* T.pollThreadEvents(context of f): clear pendingEvents, Thread.interrupted()
   on f's Java thread, then executeInterrupts: getInterrupts clears the flag
   and one queued raise is taken. *)
PollT(f) ==
    /\ jint' = [jint EXCEPT ![f] = FALSE]
    /\ pendEv' = [pendEv EXCEPT ![f] = FALSE]
    /\ IF flagT /\ pending > 0
         THEN /\ flagT' = FALSE
              /\ pending' = pending - 1
              /\ taken' = [taken EXCEPT ![f] = @ + 1]
              /\ bad' = (bad \/ control /= f)
         ELSE /\ flagT' = FALSE
              /\ UNCHANGED <<pending, taken, bad>>

FiberUnchanged == UNCHANGED <<xpc, xr, xub, sent>>

(* Ruby code between switches. A checkpoint polls only if pendingEvents is set. *)
Work(f) ==
    /\ pc[f] = "work"
    /\ IF pendEv[f]
         THEN /\ Goto(f, IF f = "R" THEN "poll" ELSE "pollOwn")
              /\ ret' = [ret EXCEPT ![f] = "push"]
         ELSE /\ Goto(f, "push")
              /\ UNCHANGED ret
    /\ UNCHANGED <<q, running, control, flagT, flagF, jint, pendEv, pending, taken, bad>>
    /\ FiberUnchanged

(* exchangeWithFiber: FiberQueue.push to the other fiber, which may run at once *)
Push(f) ==
    /\ pc[f] = "push"
    /\ q' = [q EXCEPT ![Other(f)] = TRUE]
    /\ control' = Other(f)
    /\ Goto(f, IF PopPolls THEN "prePoll" ELSE "pop")
    /\ UNCHANGED <<ret, running, flagT, flagF, jint, pendEv, pending, taken, bad>>
    /\ FiberUnchanged

(* mutation only: executeTask's poll before blocking, as if the waiting fiber
   took T's interrupts *)
PrePoll(f) ==
    /\ pc[f] = "prePoll"
    /\ PollT(f)
    /\ Goto(f, "pop")
    /\ UNCHANGED <<ret, q, running, control, flagF>>
    /\ FiberUnchanged

(* FiberQueue.pop: ArrayBlockingQueue.take throws InterruptedException when the
   Java thread is interrupted; pop catches it and takes again. *)
Pop(f) ==
    /\ pc[f] = "pop"
    /\ \/ /\ jint[f]
          /\ jint' = [jint EXCEPT ![f] = FALSE]
          /\ UNCHANGED <<pc, q>>
       \/ /\ ~jint[f]
          /\ q[f]
          /\ q' = [q EXCEPT ![f] = FALSE]
          /\ Goto(f, "setRun")
          /\ UNCHANGED jint
    /\ UNCHANGED <<ret, running, control, flagT, flagF, pendEv, pending, taken, bad>>
    /\ FiberUnchanged

(* exchangeWithFiber after pop: setRunningFiberThread, then pollThreadEvents *)
SetRun(f) ==
    /\ pc[f] = "setRun"
    /\ running' = f
    /\ Goto(f, IF f = "R" THEN "poll" ELSE "pollOwn")
    /\ ret' = [ret EXCEPT ![f] = "work"]
    /\ UNCHANGED <<q, control, flagT, flagF, jint, pendEv, pending, taken, bad>>
    /\ FiberUnchanged

(* R's RubyThread is T itself *)
PollR ==
    /\ pc["R"] = "poll"
    /\ PollT("R")
    /\ Goto("R", ret["R"])
    /\ UNCHANGED <<ret, q, running, control, flagF>>
    /\ FiberUnchanged

(* F.pollThreadEvents: F's own interrupts first (its own queue is empty) *)
PollOwn ==
    /\ pc["F"] = "pollOwn"
    /\ jint' = [jint EXCEPT !["F"] = FALSE]
    /\ pendEv' = [pendEv EXCEPT !["F"] = FALSE]
    /\ flagF' = FALSE
    /\ Goto("F", "ownerRead")
    /\ UNCHANGED <<ret, q, running, control, flagT, pending, taken, bad>>
    /\ FiberUnchanged

(* fiberOwner(): poll T only while T.running() is this fiber *)
OwnerRead ==
    /\ pc["F"] = "ownerRead"
    /\ Goto("F", IF running = "F" THEN "ownerPoll" ELSE ret["F"])
    /\ UNCHANGED <<ret, q, running, control, flagT, flagF, jint, pendEv, pending, taken, bad>>
    /\ FiberUnchanged

OwnerPoll ==
    /\ pc["F"] = "ownerPoll"
    /\ PollT("F")
    /\ Goto("F", ret["F"])
    /\ UNCHANGED <<ret, q, running, control, flagF>>
    /\ FiberUnchanged

FiberStep(f) ==
    \/ Work(f) \/ Push(f) \/ PrePoll(f) \/ Pop(f) \/ SetRun(f)
    \/ (f = "R" /\ PollR)
    \/ (f = "F" /\ (PollOwn \/ OwnerRead \/ OwnerPoll))

-----------------------------------------------------------------------------
(* Thread#raise from another thread: genericRaise, then T.interrupt() *)
XUnchanged == UNCHANGED <<pc, ret, q, running, control, pending, taken, bad>>

Raiser ==
    \/ /\ xpc = "enq"            \* pendingInterruptEnqueue
       /\ pending' = pending + 1
       /\ sent' = sent + 1
       /\ xpc' = "flag"
       /\ UNCHANGED <<pc, ret, q, running, control, flagT, flagF, jint, pendEv, taken, bad, xr, xub>>
    \/ /\ xpc = "flag"           \* setInterrupt
       /\ flagT' = TRUE
       /\ xpc' = "readRun"
       /\ UNCHANGED <<flagF, jint, pendEv, xr, xub, sent>>
       /\ XUnchanged
    \/ /\ xpc = "readRun"        \* running()
       /\ xr' = running
       /\ xpc' = IF running = "F" THEN "fInt" ELSE "readUnblock"
       /\ UNCHANGED <<flagT, flagF, jint, pendEv, xub, sent>>
       /\ XUnchanged
    \/ /\ xpc = "fInt"           \* F.interrupt(): flag, its unblockFunc, its pendingEvents
       /\ flagF' = TRUE
       /\ jint' = IF Unblocked("F") THEN [jint EXCEPT !["F"] = TRUE] ELSE jint
       /\ pendEv' = [pendEv EXCEPT !["F"] = TRUE]
       /\ xpc' = "readUnblock"
       /\ UNCHANGED <<flagT, xr, xub, sent>>
       /\ XUnchanged
    \/ /\ xpc = "readUnblock"    \* Unblocker task = this.unblockFunc
       /\ xub' = Unblocked("R")
       /\ xpc' = "wake"
       /\ UNCHANGED <<flagT, flagF, jint, pendEv, xr, sent>>
       /\ XUnchanged
    \/ /\ xpc = "wake"           \* task.wakeup: interrupt R's Java thread
       /\ jint' = IF xub THEN [jint EXCEPT !["R"] = TRUE] ELSE jint
       /\ xpc' = "ev"
       /\ UNCHANGED <<flagT, flagF, pendEv, xr, xub, sent>>
       /\ XUnchanged
    \/ /\ xpc = "ev"             \* getContext().pendingEvents = true
       /\ pendEv' = [pendEv EXCEPT !["R"] = TRUE]
       /\ xpc' = IF sent < N THEN "enq" ELSE "done"
       /\ UNCHANGED <<flagT, flagF, jint, xr, xub, sent>>
       /\ XUnchanged

-----------------------------------------------------------------------------
Next == FiberStep("R") \/ FiberStep("F") \/ Raiser

Spec == Init /\ [][Next]_vars
        /\ WF_vars(FiberStep("R")) /\ WF_vars(FiberStep("F")) /\ WF_vars(Raiser)

(* Only the fiber holding control takes T's interrupts (MRI: th->ec). *)
TakeWithControl == ~bad

(* At most one fiber runs Ruby code: only the control holder is active. *)
OneRunning == \A f \in Fibers : pc[f] \in Active => control = f

(* The handoff never finds a full slot (FiberQueue.push "fiber queue full"). *)
NoFullPush == \A f \in Fibers : pc[f] = "push" => ~q[Other(f)]

(* Every raise is taken. With one raise there is no second raise left behind
   by getInterrupts clearing the flag (CRuby does the same). *)
Delivered == <>(xpc = "done" /\ pending = 0)
=============================================================================
