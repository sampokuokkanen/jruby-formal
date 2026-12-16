# Process exit with a killed thread still running

No model. Finding #23.

`ThreadService.teardown` ends other threads with `rth.kill(context)` then `rth.join` with no limit. `RubyThread.kill` returns at once when `killed` is already set. So a thread that was killed earlier and is still running its `ensure` (or `scheduler_close` from `dispose`) gets no interrupt, and exit waits forever.

CRuby's `rb_thread_terminate_all` calls `terminate_all`, which queues `RUBY_FATAL_THREAD_TERMINATED` with `rb_threadptr_pending_interrupt_enque` directly. It does not go through `rb_thread_kill`, whose `to_kill` check matches JRuby's.

| script | CRuby 4.0.10 | JRuby |
|---|---|---|
| `kill_ensure_repro.rb` (killed, `ensure` sleeps) | exits at once | hangs (killed after 20 s) |
| same without the explicit `kill` | hangs | hangs |
| `kill_scheduler_repro.rb` (killed, scheduler waits on a blocked fiber) | exits after the 3 s join | hangs, 100% CPU |

Without the earlier `kill` both hang, because one terminate interrupt is used up by the first `ensure`. That is the same on both.
