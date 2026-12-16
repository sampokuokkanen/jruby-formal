---------------------------- MODULE MutexOwner ----------------------------
(***************************************************************************)
(* JRuby's Mutex is a ReentrantLock plus two fields, lockingThread and    *)
(* lockingFiber, that name the Ruby thread and fiber holding it. Mutex#lock*)
(* reads them to raise "deadlock; lock already owned by another fiber      *)
(* belonging to the same thread" instead of blocking forever.             *)
(*                                                                         *)
(* MutexLock.unlock clears them. Mutex#sleep without a scheduler waits in  *)
(* Condition.await, which releases and retakes the ReentrantLock without  *)
(* going through unlock or lock, so it neither clears nor sets them.      *)
(*                                                                         *)
(* Fiber A of thread T locks m and sleeps. Thread X may lock and unlock m *)
(* meanwhile. A wakes, yields still holding m, and T's root fiber R locks *)
(* m, which must raise the deadlock error (CRuby: rb_mutex_lock).         *)
(*                                                                         *)
(* Version "fixed": sleep sets the owner fields again after await, as the *)
(* scheduler path's relock does.                                          *)
(***************************************************************************)
CONSTANTS Version, XLocks

None == "None"
Holders == {"A", "X", "R"}

VARIABLES
    apc, xpc, rpc,
    holder,      \* ReentrantLock owner (a Java thread)
    lockThread,  \* Mutex.lockingThread: "T", "X" or None
    lockFiber,   \* Mutex.lockingFiber: "A", "X", "R" or None
    rResult

vars == <<apc, xpc, rpc, holder, lockThread, lockFiber, rResult>>

RubyThreadOf(f) == IF f = "X" THEN "X" ELSE "T"

TypeOK ==
    /\ holder \in Holders \cup {None}
    /\ lockThread \in {"T", "X", None}
    /\ lockFiber \in Holders \cup {None}
    /\ rResult \in {"none", "deadlockError", "locked"}

Init ==
    /\ apc = "lock"
    /\ xpc = IF XLocks THEN "lock" ELSE "done"
    /\ rpc = "wait"
    /\ holder = None
    /\ lockThread = None /\ lockFiber = None
    /\ rResult = "none"

(* Mutex#lock after acquiring: set the owner fields *)
Acquire(f) ==
    /\ holder = None
    /\ holder' = f
    /\ lockThread' = RubyThreadOf(f)
    /\ lockFiber' = f

(* MutexLock.unlock: clear the fields, then release *)
Release ==
    /\ holder' = None
    /\ lockThread' = None
    /\ lockFiber' = None

-----------------------------------------------------------------------------
(* Fiber A of T: m.synchronize { m.sleep(t); Fiber.yield } *)
A ==
    \/ /\ apc = "lock" /\ Acquire("A") /\ apc' = "sleep"
       /\ UNCHANGED <<xpc, rpc, rResult>>
    \/ /\ apc = "sleep"           \* Condition.await releases the lock only
       /\ holder' = None
       /\ apc' = "wake"
       /\ UNCHANGED <<xpc, rpc, lockThread, lockFiber, rResult>>
    \/ /\ apc = "wake"            \* await retakes the lock
       /\ holder = None
       /\ holder' = "A"
       /\ IF Version = "fixed"
            THEN lockThread' = "T" /\ lockFiber' = "A"
            ELSE UNCHANGED <<lockThread, lockFiber>>
       /\ apc' = "yield"
       /\ UNCHANGED <<xpc, rpc, rResult>>
    \/ /\ apc = "yield"           \* Fiber.yield while holding m: R runs
       /\ apc' = "suspended"
       /\ rpc' = "lock"
       /\ UNCHANGED <<xpc, holder, lockThread, lockFiber, rResult>>

(* Thread X: m.synchronize {} *)
X ==
    \/ /\ xpc = "lock" /\ Acquire("X") /\ xpc' = "unlock"
       /\ UNCHANGED <<apc, rpc, rResult>>
    \/ /\ xpc = "unlock" /\ Release /\ xpc' = "done"
       /\ UNCHANGED <<apc, rpc, rResult>>

(* T's root fiber R: m.lock while A holds m and is suspended *)
R ==
    \/ /\ rpc = "lock"
       /\ IF lockThread = "T" /\ lockFiber /= "R"
            THEN /\ rResult' = "deadlockError"
                 /\ rpc' = "done"
                 /\ UNCHANGED <<holder, lockThread, lockFiber>>
            ELSE /\ rpc' = "block"     \* lockInterruptibly
                 /\ UNCHANGED <<holder, lockThread, lockFiber, rResult>>
       /\ UNCHANGED <<apc, xpc>>
    \/ /\ rpc = "block"
       /\ Acquire("R")
       /\ rResult' = "locked"
       /\ rpc' = "done"
       /\ UNCHANGED <<apc, xpc>>

\* X may stay blocked behind A for good; only R matters here
Done == rpc = "done"

Next == A \/ X \/ R \/ (Done /\ UNCHANGED vars)

Spec == Init /\ [][Next]_vars /\ WF_vars(A) /\ WF_vars(X) /\ WF_vars(R)

-----------------------------------------------------------------------------
(* While A holds the lock outside await, the fields name A. *)
OwnerKnown == (holder = "A" /\ apc \in {"yield", "suspended"})
                => (lockThread = "T" /\ lockFiber = "A")

(* R's lock returns, with the deadlock error since A keeps m. *)
RGetsDeadlockError == <>(rResult = "deadlockError")
=============================================================================
