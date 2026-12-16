# First prepend on a class

Model: `PrependFirst.tla`. Pinned to jruby/jruby `b88a757650dc` (branch `prepend-origin-race`, the #10308 fix).

On the first `prepend`, JRuby creates a `PrependedModule` (the holder), moves the class's method table to it, makes it the class's superclass, and inserts the prepended module above it. Other threads can look up or define methods on the same class at the same time. JRuby has no GVL, so these steps really interleave.

## Actions

| Action | Java |
|---|---|
| Writer `share` | `PrependedModule(...)`: `this.methods = prependedClass.getMethodsForWrite()` |
| Writer `clear` | `PrependedModule.takeOriginMethods`: `origin.methods = null` (in the constructor before the fix) |
| Writer `loc` | `PrependedModule(...)`: `prependedClass.methodLocation = this` |
| Writer `link` | `RubyModule.doPrependModule`: `superClass(origin)` |
| Writer `include` | `RubyModule.doPrependModule`: module wrapper inserted above the holder |
| Reader | `RubyModule.searchMethodEntryInner`: per module, `searchMethodCommon`, then `getSuperClass` |
| Definer | `RubyModule.addMethod`: `getMethodLocation()`, then `getMethodsForWrite().put` |

## Properties

- `ReaderFindsValue`: a lookup during the prepend finds the inherited method (#10308).
- `ValueInHolder`: afterwards, the class's own methods are found in the holder.
- `PrependedFirst`: afterwards, the prepended module's method is found before the class's own method.
- `Terminates`: all threads finish.

## Configs

| Config | Expect | Meaning |
|---|---|---|
| `PrependFirst.cfg` | pass | Fixed order, reader only |
| `before_10308.cfg` | fail `ReaderFindsValue` | Replay of #10308 |
| `define_race.cfg` | fail `PrependedFirst` | Open finding below |

## Findings

### #10308: inherited methods missing during prepend (fixed on branch)

The old order cleared the class's table before linking the holder. A lookup in that window found neither table. Ruby test: `spec/ruby/core/module/prepend_spec.rb`, "keeps inherited methods visible to other threads during the first prepend".

### define_method during the first prepend lands above the prepended module (open)

The definer reads `methodLocation` while it is still the class itself. The writer then clears the class's table. The definer's `getMethodsForWrite()` sees `null` and creates a new table on the class. The new method now shadows the prepended module, so `M#late` never runs.

Ruby test: `define_race_test.rb`. JRuby fails within 20000 rounds in some runs, on round 2233 and 484 in two runs on `b88a757650dc`, and passes 200000 rounds in others. CRuby 3.4.12 passes 200000 rounds. One JRuby run also reported one error (not a failure) that I could not reproduce or capture.

The #10308 fix does not cause this. The old order has the same window.

## Not modelled

- Java memory model. TLC explores sequentially consistent interleavings. The fix relies on `methods` being volatile: a reader that sees `methods == null` also sees the new `superClass` (a plain field).
- Method cache and invalidation (`searchWithCache`, generation tokens).
- Refined methods moved back by `takeOriginMethods`.
- Subclass lists (`replaceSubclass`, `addSubclass`), modules prepended into modules, and a second prepend.
- `method.dup()` and `setImplementationClass` in `addMethod` when the class already has prepends.

## Second symptom: NullPointerException

Looping `define_race_test.rb` (12 runs of 20000 rounds) also gave 4 runs with a Java NullPointerException: "Cannot enter synchronized block because the return value of `RubyModule.getMethodsForWrite()` is null", from `addMethodInternal` under `define_method`. `getMethodsForWrite` reads `methods == null`, then its `compareAndSet(null, new)` fails because the `PrependedModule` constructor has just created the table through `getMethodsForWrite()`, and its re-read of `this.methods` comes after `takeOriginMethods` (upstream master: the constructor itself) set it to null. `PrependFirst.tla` models `getMethodsForWrite` as one atomic step, so it does not show this interleaving.

The model now splits `getMethodsForWrite` into read, CAS and re-read, and has `ParentEmpty` for a class with no methods yet. `define_race_npe.cfg` fails `NoNullPointer` (the NullPointerException above). `Locked` models a possible fix where `addMethod` and the first `doPrependModule` take one lock: `fixed_locked.cfg` and `fixed_locked_empty.cfg` pass `PrependedFirst`, `NoNullPointer` and `Terminates`.
