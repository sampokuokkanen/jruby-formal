# Concurrent define_finalizer

No model. `finalizer_repro.rb` runs child processes in which N threads call `ObjectSpace.define_finalizer` on one object at once, each with its own proc, and counts how many run at exit.

`RubyBasicObject.addFinalizer` reads `__finalizer__`, creates a `Finalizer` and registers it when missing, with no lock, so two threads can each create one. `Finalizer.addFinalizer` sets `firstFinalizer` and appends to a plain `ArrayList` without synchronization.

16 threads, 60 rounds: JRuby ran all 16 in 53 rounds, 15 in 6, 13 in 1. CRuby 4.0.10 ran all 16 every time (30 rounds). Finding #18.
