# Queue, SizedQueue and ConditionVariable with scheduler fibers

No model. Uses CRuby's test scheduler (`core/fiber/scheduler_hooks/scheduler.rb`).

- `fiber_queue_stress.rb`: 3 fiber and 3 thread producers, the same for consumers, on one `Queue` or `SizedQueue`, plus fibers and threads waiting on one `ConditionVariable`. 100 rounds: every item consumed once, every waiter woken, no hang on either Ruby.
- `fiber_queue_edges.rb`: `close` waking fibers, `timeout:` (including 0), `num_waiting`, `clear` and `max=` waking pushers, `Fiber#raise`/`kill` during `pop`, CV timeout and signal, `Mutex` contention and `Mutex#sleep`. Output `cruby-4.0.10.txt` vs `jruby.txt`: same except the `ClosedQueueError` name (api_probe).

Killing the thread of a hung case led to #23 (`core/thread/exit_teardown`).
