# Shared runtime state under parallel threads

Model: `SingletonClass.tla`. Pinned to jruby/jruby `b88a757650dc`.

`stress.rb` starts 8 threads at once on a fresh object or class for about 20 kinds of change (instance variables, singleton classes, `define_method`, `include`, `prepend`, `extend`, `const_set`, class variables, subclasses, `object_id`, symbols, `-@`, `attr_accessor`, `alias_method`, `method_missing`, autoload) and checks afterwards that nothing was lost. CRuby 4.0.10 is the control and reports nothing.

## Singleton class (finding #17)

`RubyBasicObject.singletonClass` calls `metaClass.toSingletonClass(this)`. A `MetaClass` attached to the object returns itself; a plain class calls `makeMetaClass`, which builds a new `MetaClass` and `setMetaClass(klass)`. Two threads can both see the plain class, both build one, and the last `setMetaClass` wins. The other thread's singleton class is orphaned with whatever was defined in it.

| Action | Java |
|---|---|
| `Read` | `metaClass.toSingletonClass(target)`: `MetaClass.attached == target`? |
| `Make` | `RubyClass.toSingletonClass` → `makeMetaClass`: `new MetaClass`, `setMetaClass` |
| `Define` | the caller adds a method or module to the class it got |

| Config | Expect | Meaning |
|---|---|---|
| `race.cfg` | fail `NoLostMethod` | Open: a defined method ends up in an orphaned class |
| `race_differs.cfg` | fail `SameSingleton` | Open: threads see different singleton classes |
| `fixed_cas.cfg` | pass | Possible fix: CAS the new `MetaClass` in, use the winner's on failure |

`singleton_repro.rb`: 4 threads, 500 rounds. JRuby: 165 rounds with differing singleton classes, 144 with a lost singleton method, 151 with a lost `extend`. CRuby 4.0.10: none.

In `stress.rb` everything else passes on JRuby.

`encoding_race.rb`: 8 threads encode to 40 encodings and create `Encoding::Converter`s at once. No corrupt output. The `ConverterNotFoundError` count differs between runs on JRuby only because the harness counts in a shared `Hash` with `+=` (not atomic); EUC-TW fails the same on both Rubies. Nothing found.

`readers.rb`: reflective reads (`instance_variables`, `ancestors`, `instance_methods`, `constants`, `subclasses`, `ObjectSpace.each_object`, `singleton_methods`, `class_variables`, `global_variables`, `Symbol.all_symbols`) while 3 threads change the same structure, plus method cache freshness after `define_method` and 6 threads requiring one file. No exceptions, no stale cache, each file loaded once: nothing found.

`lazy_init.rb`: lazily created per-object state first touched by 6 threads, 300 rounds. `Module.new` singleton methods get lost (#17 again; `Class.new` is fine, its metaclass is created eagerly). `ObjectSpace::WeakKeyMap` loses entries in 21 rounds (candidate C). `Thread#[]=` and `thread_variable_set` on one shared thread, `WeakMap`, class-level and String/Array/Exception/Proc instance variables, `autoload` registration, `Struct` and `Data`: fine. CRuby: nothing.
