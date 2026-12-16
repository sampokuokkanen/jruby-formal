# Module#refine

No model.

- `refine_repro.rb` (finding #19): 6 threads call `refine` on one class inside one module at once (`mod.module_eval { refine(klass) { define_method ... } }`). `RubyModule.refine` reads `refinements.get(klass)` and creates a new refinement when it is null, with no lock. JRuby, 200 rounds: 97 rounds returned different refinements, and in exactly those some refined methods were not callable after `using`. CRuby 4.0.10: none.
- `send_refine_repro.rb` (finding #20): `mod.send(:refine, String) { def m2 = 2 }` then `using mod`. CRuby calls `m2`; JRuby raises `NoMethodError`. Root cause: the method is **private**. A refine block written directly at the top level inherits the top level's private default visibility, because `yieldRefineBlock` does not reset it; `yieldUnder` (`module_eval`, `class_eval`, `Class.new`, ...) does `block.getBinding().setVisibility(PUBLIC)` and restores it. So `send(:m2)` works, `respond_to?` is false, and `Refinement#instance_methods(false)` is `[]`. Nested in `module_eval`, the visibility is already public.
- `visibility_probe.rb`: default visibility of `def` in top-level blocks for `Class.new`, `Module.new`, `class_eval`, `module_eval`, `class_exec`, `Struct.new`, `Data.define`, `refine`, `singleton_class.class_eval`, `instance_eval`. Only `refine` differs.
