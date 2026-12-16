---------------------------- MODULE PrependFirst ----------------------------
(***************************************************************************)
(* The first Module#prepend on a class, as RubyModule.doPrependModule and *)
(* PrependedModule do it, racing a method lookup and a method definition  *)
(* on other threads.                                                       *)
(*                                                                         *)
(* Classes: Child < Parent < Top. Parent defines `value`. The prepended    *)
(* module M (its include wrapper is "Wrap") defines `late`. The holder     *)
(* ("Holder") is the PrependedModule that takes Parent's methods.          *)
(*                                                                         *)
(* Writer  = Parent.prepend(M)                                             *)
(* Reader  = Child#value lookup (RubyModule.searchMethodEntryInner)        *)
(* Definer = Parent.define_method(:late) (RubyModule.addMethod)            *)
(***************************************************************************)
EXTENDS Naturals, Sequences

CONSTANTS
    Fixed,        \* TRUE: order of the #10308 fix; FALSE: the order before it
    WithDefiner,  \* TRUE: a third thread defines Parent#late during the prepend
    ParentEmpty,  \* TRUE: Parent has no method table yet (a fresh Class.new);
                  \* the PrependedModule constructor's getMethodsForWrite creates it
    Locked        \* TRUE: possible fix, addMethod and the first doPrependModule hold one lock
                  \* (say, the module's), so the definer never runs inside the prepend

Mods    == {"Child", "Parent", "Holder", "Wrap", "Top"}
None    == "None"
NoTable == "NoTable"     \* RubyModule.methods == null
Tables  == {"TTop", "TParent", "TWrap", "TNew"}

VARIABLES
    tbl,       \* RubyModule.methods: which table object each module points at
    contents,  \* method names in each table object
    super,     \* RubyModule.superClass
    loc,       \* RubyModule.methodLocation (getMethodLocation)
    wpc,       \* writer: index into WriterSteps
    rpc, rmod, found,  \* reader: step, module being searched, result
    dpc, dloc,         \* definer: step, methodLocation it read
    npe                \* getMethodsForWrite returned null: NullPointerException

vars == <<tbl, contents, super, loc, wpc, rpc, rmod, found, dpc, dloc, npe>>

(* share   : PrependedModule constructor, this.methods = getMethodsForWrite()
   clear   : prependedClass.methods = null (ctor before the fix, takeOriginMethods after)
   loc     : prependedClass.methodLocation = this
   link    : superClass(origin) in doPrependModule
   include : M's wrapper inserted between Parent and Holder *)
WriterSteps ==
    IF Fixed THEN <<"share", "loc", "link", "clear", "include">>
             ELSE <<"share", "clear", "loc", "link", "include">>

TypeOK ==
    /\ tbl \in [Mods -> Tables \cup {NoTable}]
    /\ contents \in [Tables -> SUBSET {"value", "late"}]
    /\ super \in [Mods -> Mods \cup {None}]
    /\ loc \in [Mods -> Mods]
    /\ wpc \in 1..(Len(WriterSteps) + 1)
    /\ rpc \in {"readTable", "readSuper", "done"}
    /\ rmod \in Mods \cup {None}
    /\ found \in BOOLEAN
    /\ dpc \in {"readLoc", "read", "cas", "reread", "done"}
    /\ dloc \in Mods \cup {None}
    /\ npe \in BOOLEAN

Init ==
    /\ tbl = [m \in Mods |->
                CASE m = "Parent" -> IF ParentEmpty THEN NoTable ELSE "TParent"
                  [] m = "Wrap"   -> "TWrap"
                  [] m = "Top"    -> "TTop"
                  [] OTHER        -> NoTable]
    /\ contents = [t \in Tables |->
                     CASE t = "TParent" -> {"value"}
                       [] t = "TWrap"   -> {"late"}
                       [] OTHER         -> {}]
    /\ super = [m \in Mods |->
                  CASE m = "Child"  -> "Parent"
                    [] m = "Parent" -> "Top"
                    [] m = "Holder" -> "Top"   \* set by the PrependedModule constructor
                    [] m = "Wrap"   -> "Holder"
                    [] OTHER        -> None]
    /\ loc = [m \in Mods |-> m]
    /\ wpc = 1
    /\ rpc = "readTable"
    /\ rmod = "Child"
    /\ found = FALSE
    /\ dpc = IF WithDefiner THEN "readLoc" ELSE "done"
    /\ dloc = None
    /\ npe = FALSE

WriterDone == wpc > Len(WriterSteps)

DefinerIdle == dpc \in {"readLoc", "done"}
WriterIdle == wpc = 1 \/ WriterDone

Writer ==
    /\ ~WriterDone
    /\ Locked => DefinerIdle
    /\ LET s == WriterSteps[wpc] IN
         CASE s = "share" ->
                \* this.methods = prependedClass.getMethodsForWrite(): creates the table if there is none
                LET t == IF tbl["Parent"] = NoTable THEN "TParent" ELSE tbl["Parent"] IN
                /\ tbl' = [tbl EXCEPT !["Holder"] = t, !["Parent"] = t]
                /\ UNCHANGED <<contents, super, loc>>
           [] s = "clear" ->
                /\ tbl' = [tbl EXCEPT !["Parent"] = NoTable]
                /\ UNCHANGED <<contents, super, loc>>
           [] s = "loc" ->
                /\ loc' = [loc EXCEPT !["Parent"] = "Holder"]
                /\ UNCHANGED <<tbl, contents, super>>
           [] s = "link" ->
                /\ super' = [super EXCEPT !["Parent"] = "Holder"]
                /\ UNCHANGED <<tbl, contents, loc>>
           [] s = "include" ->
                /\ super' = [super EXCEPT !["Parent"] = "Wrap"]
                /\ UNCHANGED <<tbl, contents, loc>>
    /\ wpc' = wpc + 1
    /\ UNCHANGED <<rpc, rmod, found, dpc, dloc, npe>>

(* searchMethodEntryInner: read this module's table, then its superclass. *)
Reader ==
    /\ rpc /= "done"
    /\ IF rpc = "readTable"
         THEN IF tbl[rmod] /= NoTable /\ "value" \in contents[tbl[rmod]]
                THEN /\ found' = TRUE
                     /\ rpc' = "done"
                     /\ UNCHANGED rmod
                ELSE /\ rpc' = "readSuper"
                     /\ UNCHANGED <<rmod, found>>
         ELSE IF super[rmod] = None
                THEN /\ rpc' = "done"
                     /\ UNCHANGED <<rmod, found>>
                ELSE /\ rmod' = super[rmod]
                     /\ rpc' = "readTable"
                     /\ UNCHANGED found
    /\ UNCHANGED <<tbl, contents, super, loc, wpc, dpc, dloc, npe>>

(* addMethod -> addMethodInternal: synchronized (getMethodLocation().getMethodsForWrite()) put.
   getMethodsForWrite:
     methods = this.methods;                                      read
     if (methods == null)
       if (!CAS(this.methods, null, new)) methods = this.methods; cas, reread
     return methods;
   A null return makes the synchronized block throw NullPointerException. *)
Put(t) == contents' = [contents EXCEPT ![t] = @ \cup {"late"}]

Definer ==
    /\ Locked => WriterIdle
    /\ \/ /\ dpc = "readLoc"
          /\ dloc' = loc["Parent"]
          /\ dpc' = "read"
          /\ UNCHANGED <<tbl, contents, npe>>
       \/ /\ dpc = "read"
          /\ IF tbl[dloc] /= NoTable
               THEN /\ Put(tbl[dloc]) /\ dpc' = "done"
               ELSE /\ dpc' = "cas" /\ UNCHANGED contents
          /\ UNCHANGED <<tbl, dloc, npe>>
       \/ /\ dpc = "cas"
          /\ IF tbl[dloc] = NoTable
               THEN /\ tbl' = [tbl EXCEPT ![dloc] = "TNew"]
                    /\ contents' = [contents EXCEPT !["TNew"] = {"late"}]
                    /\ dpc' = "done"
               ELSE /\ dpc' = "reread" /\ UNCHANGED <<tbl, contents>>
          /\ UNCHANGED <<dloc, npe>>
       \/ /\ dpc = "reread"
          /\ IF tbl[dloc] /= NoTable
               THEN Put(tbl[dloc]) /\ UNCHANGED npe
               ELSE npe' = TRUE /\ UNCHANGED contents
          /\ dpc' = "done"
          /\ UNCHANGED <<tbl, dloc>>
    /\ UNCHANGED <<super, loc, wpc, rpc, rmod, found>>

Done == WriterDone /\ rpc = "done" /\ dpc = "done"

Next == Writer \/ Reader \/ Definer \/ (Done /\ UNCHANGED vars)

Spec == Init /\ [][Next]_vars /\ WF_vars(Writer \/ Reader \/ Definer)

-----------------------------------------------------------------------------
(* Module where a lookup of name n starting at m finds it. *)
RECURSIVE Owner(_, _)
Owner(m, n) ==
    IF m = None THEN None
    ELSE IF tbl[m] /= NoTable /\ n \in contents[tbl[m]] THEN m
    ELSE Owner(super[m], n)

(* #10308: a lookup that runs during the prepend still finds Parent#value. *)
ReaderFindsValue == rpc = "done" => found

(* After the prepend, Parent's methods live only in the holder. *)
ValueInHolder == Done => Owner("Child", "value") = "Holder"

(* M#late runs before Parent#late, even if Parent#late was defined during
   the prepend. Fails when the definer writes a new table on Parent itself. *)
PrependedFirst == Done => Owner("Parent", "late") = "Wrap"

(* define_method never hits a null table. *)
NoNullPointer == ~npe

Terminates == <>Done
=============================================================================
