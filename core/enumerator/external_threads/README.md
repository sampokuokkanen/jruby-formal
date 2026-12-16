# External enumerators across threads

No model (same shape as `core/runtime/shared_state/SingletonClass.tla`: check, create, publish).

- `probe.rb`: `next`/`peek`/`rewind`/`feed` called from different threads, `StopIteration#result`, lazy enumerators, `next` inside a `Fiber`. Output `cruby-4.0.10.txt` vs `jruby.txt`: only the concurrent case differs.
- `next_race_repro.rb` (finding #29): generator that sleeps per element, 4 threads, 150 rounds. CRuby: 3 `FiberError`s every round, no duplicates. JRuby: duplicate values in 135 rounds (341 extra values). `Enumerator#next_values` (`core/src/main/ruby/jruby/kernel/enumerator.rb`) does `unless @__generator__ ... @__generator__ ||= FiberGenerator.new`, and `FiberGenerator#next_values` does `reset unless @fiber&.alive?`; neither is atomic. CRuby's `get_next_values` has the same check but runs in C under the GVL.
