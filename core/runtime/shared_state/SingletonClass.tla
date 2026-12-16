--------------------------- MODULE SingletonClass ---------------------------
(***************************************************************************)
(* RubyBasicObject.singletonClass -> metaClass.toSingletonClass(target):   *)
(* a MetaClass attached to target returns itself, a plain class calls      *)
(* target.makeMetaClass, which builds a MetaClass and setMetaClass(klass). *)
(* Threads in Threads each take the singleton class of one fresh object   *)
(* and define a method in it (define_singleton_method, extend, ...).      *)
(*                                                                         *)
(* Version "cas": possible fix, install the new MetaClass with a CAS from *)
(* the class read, and use the winner's on failure.                      *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS Threads, Version

VARIABLES
    meta,     \* the object's metaClass: "Object" or a thread id (whose MetaClass it is)
    pc,       \* per thread: "read", "make", "define", "done"
    seen,     \* per thread: metaClass it read
    mine,     \* per thread: singleton class it got
    defined   \* per singleton class: threads whose method went into it

vars == <<meta, pc, seen, mine, defined>>
Klasses == {"Object"} \cup Threads
None == "none"

Init ==
    /\ meta = "Object"
    /\ pc = [t \in Threads |-> "read"]
    /\ seen = [t \in Threads |-> None]
    /\ mine = [t \in Threads |-> None]
    /\ defined = [k \in Klasses |-> {}]

Read(t) ==
    /\ pc[t] = "read"
    /\ seen' = [seen EXCEPT ![t] = meta]
    /\ IF meta \in Threads            \* MetaClass.toSingletonClass: attached == target
         THEN /\ mine' = [mine EXCEPT ![t] = meta] /\ pc' = [pc EXCEPT ![t] = "define"]
         ELSE /\ pc' = [pc EXCEPT ![t] = "make"] /\ UNCHANGED mine
    /\ UNCHANGED <<meta, defined>>

(* makeMetaClass: new MetaClass(...); setMetaClass(klass) *)
Make(t) ==
    /\ pc[t] = "make"
    /\ IF Version = "current" \/ meta = seen[t]
         THEN /\ meta' = t /\ mine' = [mine EXCEPT ![t] = t]
         ELSE /\ mine' = [mine EXCEPT ![t] = meta] /\ UNCHANGED meta   \* CAS lost: use the winner's
    /\ pc' = [pc EXCEPT ![t] = "define"]
    /\ UNCHANGED <<seen, defined>>

Define(t) ==
    /\ pc[t] = "define"
    /\ defined' = [defined EXCEPT ![mine[t]] = @ \cup {t}]
    /\ pc' = [pc EXCEPT ![t] = "done"]
    /\ UNCHANGED <<meta, seen, mine>>

Next == \E t \in Threads : Read(t) \/ Make(t) \/ Define(t)
Spec == Init /\ [][Next]_vars

AllDone == \A t \in Threads : pc[t] = "done"

(* Every thread got the same singleton class: the one the object has. *)
SameSingleton == AllDone => \A t \in Threads : mine[t] = meta

(* No defined method is lost: they all sit in the object's metaClass. *)
NoLostMethod == AllDone => defined[meta] = Threads
=============================================================================
