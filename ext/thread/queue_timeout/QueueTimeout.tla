---------------------------- MODULE QueueTimeout ----------------------------
(***************************************************************************)
(* Queue#pop(timeout: 0) and SizedQueue#push(x, timeout: 0) must never   *)
(* block (CRuby: queue_do_pop and rb_szqueue_push return nil at once).   *)
(* JRuby checks count once, outside any lock. If the queue looks ready,  *)
(* timeoutNS stays 0, which means "no timeout", so the call runs the     *)
(* untimed BLOCKING_TAKE_TASK or blockingPutTask.                        *)
(*                                                                         *)
(* Scenario "pop": Z calls pop(timeout: 0) and O calls pop on a queue    *)
(* holding one item. Scenario "push": Z calls push(x, timeout: 0) and O  *)
(* calls push on an empty SizedQueue(1). In both, "avail" is what they  *)
(* race for: items for pop, free slots for push. If O takes it between  *)
(* Z's check and Z's take, Z waits forever.                              *)
(*                                                                         *)
(* Scenario "shrink": SizedQueue#max= shrank the queue from 3 to 1, so   *)
(* it holds 3 items. CRuby's push treats len >= max as full.            *)
(* SizedQueue.push(x, true) and push(x, timeout: t) test count ==        *)
(* capacity, so they enqueue; push(x, timeout: 0) tests the same, then  *)
(* putInternal tests count >= capacity and waits forever.                *)
(*                                                                         *)
(* Scenario "clear": same shrunk queue, thread Z blocks in push, O calls *)
(* clear. clearInternal signals notFull only if the old count equals     *)
(* capacity, so with more items than the max nobody wakes Z, though the *)
(* queue is now empty. CRuby's clear wakes every pusher.                 *)
(*                                                                         *)
(* Version "fixed": the zero-timeout call polls once under the lock, and *)
(* every full test is count >= capacity.                                 *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS Scenario, Mode, Version

ASSUME Scenario \in {"pop", "push", "shrink", "clear"}
ASSUME Mode \in {"nonblock", "zero", "timed"}
ASSUME Version \in {"current", "fixed"}

VARIABLES
    zpc, opc,
    avail,      \* "pop", "push": items or free slots both threads race for
    count, cap, \* "shrink": SizedQueue count and capacity
    overfilled, \* a push enqueued while count >= capacity
    signalled   \* "clear": notFull.signal() reached Z in await

vars == <<zpc, opc, avail, count, cap, overfilled, signalled>>

Race == Scenario \in {"pop", "push"}

TypeOK ==
    /\ zpc \in {"check", "task", "waiting", "done"}
    /\ opc \in {"take", "clear", "done"}
    /\ avail \in 0..1
    /\ count \in 0..4 /\ cap \in 1..3
    /\ overfilled \in BOOLEAN
    /\ signalled \in BOOLEAN

Init ==
    /\ zpc = IF Scenario = "clear" THEN "task" ELSE "check"
    /\ opc = CASE Race -> "take" [] Scenario = "clear" -> "clear" [] OTHER -> "done"
    /\ avail = 1
    /\ count = 3 /\ cap = 1
    /\ overfilled = FALSE
    /\ signalled = FALSE

-----------------------------------------------------------------------------
(* Race scenarios *)

(* Queue.pop(ctx, opts) / SizedQueue.push(ctx, x, opts):                 *)
(*   if (timeoutNS == 0 && count.get() == 0) return nil;  (push: == cap) *)
(*   popCommon -> executeTaskBlocking(BLOCKING_TAKE_TASK)                 *)
(* fixed: pollInternal / offerInternal, nil when nothing is there.       *)
ZCheckRace ==
    /\ Race /\ zpc = "check"
    /\ IF Version = "current"
         THEN IF avail = 0 THEN zpc' = "done" ELSE zpc' = "task"
         ELSE /\ zpc' = "done"
              /\ avail' = IF avail > 0 THEN avail - 1 ELSE 0
    /\ UNCHANGED <<opc, count, cap, overfilled, signalled>>
    /\ Version = "current" => UNCHANGED avail

(* takeInternal / putInternal: while (count == 0) notEmpty.await();       *)
ZTask ==
    /\ Race /\ zpc = "task"
    /\ IF avail > 0
         THEN zpc' = "done" /\ avail' = avail - 1
         ELSE zpc' = "waiting" /\ UNCHANGED avail
    /\ UNCHANGED <<opc, count, cap, overfilled, signalled>>

(* Nobody else ever adds an item or frees a slot, so Z stays in await.   *)

(* O: plain pop / push, one atomic step under the lock *)
OTake ==
    /\ opc = "take" /\ avail > 0
    /\ opc' = "done" /\ avail' = avail - 1
    /\ UNCHANGED <<zpc, count, cap, overfilled, signalled>>

-----------------------------------------------------------------------------
(* Shrink scenario: one thread, count = 3, capacity = 1 *)

Full(c, k) == IF Version = "current" THEN c = k ELSE c >= k

Enqueue ==
    /\ count' = count + 1
    /\ overfilled' = (count >= cap)

ZCheckShrink ==
    /\ Scenario = "shrink" /\ zpc = "check"
    /\ CASE Mode = "nonblock" ->
              \* offerInternal: count == capacity -> false -> "queue full"
              IF Full(count, cap)
                THEN zpc' = "done" /\ UNCHANGED <<count, overfilled>>
                ELSE zpc' = "done" /\ Enqueue
         [] Mode = "zero" ->
              \* push(ctx, x, opts): timeoutNS == 0 && count.get() == capacity
              IF Full(count, cap)
                THEN zpc' = "done" /\ UNCHANGED <<count, overfilled>>
                ELSE zpc' = "task" /\ UNCHANGED <<count, overfilled>>
         [] Mode = "timed" ->
              \* offerInternal(timeout): while (count == capacity) awaitNanos
              IF Full(count, cap)
                THEN zpc' = "done" /\ UNCHANGED <<count, overfilled>>
                ELSE zpc' = "done" /\ Enqueue
    /\ UNCHANGED <<opc, avail, cap, signalled>>

(* blockingPutTask -> putInternal: while (count.get() >= capacity) await *)
ZPutInternal ==
    /\ Scenario \in {"shrink", "clear"} /\ zpc = "task"
    /\ IF count >= cap
         THEN zpc' = "waiting" /\ UNCHANGED <<count, overfilled>>
         ELSE zpc' = "done" /\ Enqueue
    /\ UNCHANGED <<opc, avail, cap, signalled>>

(* Clear scenario: Z waits in putInternal, O clears *)

(* notFull.await returns once signalled; putInternal tests count again *)
ZWake ==
    /\ zpc = "waiting" /\ signalled
    /\ zpc' = "task" /\ signalled' = FALSE
    /\ UNCHANGED <<opc, avail, count, cap, overfilled>>

(* clearInternal: if (count.getAndSet(0) == capacity) notFull.signal();  *)
(* A signal with nobody in await is lost, as with any Condition.         *)
OClear ==
    /\ opc = "clear"
    /\ opc' = "done" /\ count' = 0
    /\ signalled' = (zpc = "waiting" /\ Full(count, cap))
    /\ UNCHANGED <<zpc, avail, cap, overfilled>>

-----------------------------------------------------------------------------

Next == ZCheckRace \/ ZTask \/ OTake \/ ZCheckShrink \/ ZPutInternal
        \/ ZWake \/ OClear

Spec == Init /\ [][Next]_vars

FairSpec == Spec /\ WF_vars(Next)

(* A zero-timeout call never sits in an untimed wait. *)
NeverWaits == zpc # "waiting"

(* A push never enqueues into a full SizedQueue. *)
NoOverfill == ~overfilled

(* "clear": the blocked push returns once the queue is emptied. *)
PusherReturns == <>(zpc = "done")

=============================================================================
