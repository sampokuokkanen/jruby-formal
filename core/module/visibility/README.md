# Method visibility

No model. Single-threaded API diffs against CRuby 4.0.10.

- `visibility_probe.rb`: `private`/`protected`/`module_function` sections with `def`, `define_method`, `attr_accessor`, `alias_method`, `private def`, blocks, `module_eval`, string `class_eval`, `instance_eval`, `Struct.new`/`Class.new` inside a private section, `initialize*`, `respond_to_missing?`, `method_missing`. One difference: `module_function` + `define_method`.
- `module_function_define_method_repro.rb` (finding #22): `defineMethodFromBlock` passes `Visibility.MODULE_FUNCTION` straight to the new method. The `def` path turns it into `PRIVATE` first (`Helpers.performNormalMethodChecksAndDetermineVisibility`). The instance method then is not public, private or protected: `o.a` works and `respond_to?` is true where CRuby raises `NoMethodError`.
- See also `core/module/refine_race` (#20): a top-level `refine` block makes its methods private.
