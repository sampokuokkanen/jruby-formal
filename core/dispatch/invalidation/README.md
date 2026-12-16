# Call-site invalidation under threads

No model. `invalidation_stress.rb`: 4 threads call `o.m` (or read a constant) in a hot loop while the main thread changes what it resolves to 10 times; then every caller must see the last value, and none may go back to an older one. JRuby default and `-Xjit.threshold=0`, 20 rounds; CRuby 2 rounds (`ROUNDS=2`; under the GVL the spinning threads starve the main thread, so full rounds take minutes).

Redefinition, `prepend`, superclass method, singleton method, `alias_method`, constant redefinition: no stale callers, no backwards values, on both. The `include module` and `method_missing` rows are stale on both by design of the test: the class's own `m` (or the superclass's) still wins over an included module or `method_missing`. Nothing found.
