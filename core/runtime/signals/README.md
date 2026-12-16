# Signal handlers

No model. Finding #30.

`SunSignalFacade.JRubySignalHandler.handle` runs the trap block on the JVM's signal thread (a new thread per signal), using that thread's `ThreadContext`; if the block raises, it forwards the exception with `Thread.main.raise`. CRuby queues the signal and runs the handler in the main thread between instructions, one at a time.

- `trap_while_blocked.rb`: the main thread blocks in `sleep`, `Queue#pop`, `SizedQueue#push`, `Mutex#lock`, `join`, `CV#wait`, `IO.select`, pipe read, `Process.wait`, `system`, a busy loop, `synchronize { sleep }`; a raising handler interrupts all of them within 0.2 to 0.4 s on both Rubies. Only the "handler runs in main" column differs.
- `trap_context_repro.rb`: inside the handler CRuby sees main's thread locals and fiber storage, `m.owned?` is true for a mutex main holds, and `m.synchronize` raises `ThreadError`. JRuby: `nil`, `nil`, `false`, and `synchronize` waits for main to release it.
- `trap_overlap_repro.rb`: 5 quick signals with a 0.2 s handler. CRuby max 1 handler at a time; JRuby 5 at once, all concurrent with the main thread.

CRuby also raises `ThreadError: can't be called from trap context` for `Mutex#synchronize` in a handler; JRuby allows it.

Code written for CRuby's guarantee (a handler never runs alongside main code or another handler; common in servers that change state from `trap`) can race on JRuby. This is an old design choice in JRuby, not a recent regression.
