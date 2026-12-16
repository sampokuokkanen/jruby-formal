# Thread exceptions

No model. `probe.rb` prints 35 cases (`report_on_exception`, `abort_on_exception`, `join`/`value` re-raising, `Thread#raise` forms, `handle_interrupt` modes, ensure on kill/raise, `fetch`, frozen thread, `Thread` subclasses). Output `cruby-4.0.10.txt` vs `jruby.txt`.

- `join_zero_repro.rb` (finding #25): `join(0)` on a thread that died with an exception returns the thread; CRuby re-raises. `RubyThread.join(context, timeout)` returns early when the timeout is <= 0 and never checks `exitingException`.
- `report SystemExit` differs between runs, not between Rubies: `exit` in a thread sends `SystemExit` to the main thread asynchronously, so it may arrive before or inside `join`.
- Message wording only: `handle_interrupt` without a block (`block is needed` without the period), `thread_variable_set` on a frozen thread (CRuby `can't modify frozen thread locals`), uninitialized `Thread` subclass (quotes). The report text of `report_on_exception` also differs (known, not compared).
