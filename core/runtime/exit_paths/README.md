# Exit paths

No model. Single-threaded diffs against CRuby 4.0.10. `a*.rb`, `b*.rb`, `c*.rb` are 21 small scripts (results in `sweep-results.txt`, first 4 lines of output each): `at_exit` starting threads, `exit` from a thread, fiber or `at_exit`, `exit!`, nested `at_exit`, `at_exit` registered from a thread or fiber, `Thread.main.raise(SystemExit)`, threads holding a `Mutex` or waiting on a `Queue` at exit, `handle_interrupt` at exit, `TERM` trap. Exit codes match.

- `trap_exit.rb` (finding #24): CRuby's `rb_ec_teardown` runs the main thread's scheduler, then the `EXIT` trap, then `at_exit` procs, then finalizers. JRuby runs the `EXIT` trap last (end of `Ruby.tearDown`, after finalizers and after shutting down the executors). Threads and fibers still work inside the trap.
- `sched_exit.rb`: the main thread's scheduler runs before `at_exit` on both.
- Not findings: a7, CRuby refuses `Thread.new` in a finalizer at exit, JRuby allows it; a9, CRuby reports a sleeping thread as `"run"` inside `at_exit`; a6, JRuby labels an `at_exit` block `<main>` instead of `block in <main>` (backtrace label, like #21).
