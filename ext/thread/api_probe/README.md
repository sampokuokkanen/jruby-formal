# Thread sync API probe

Not a TLA+ model. `probe.rb` prints the return value or error of about 80 calls on `Mutex`, `ConditionVariable`, `Queue`, `SizedQueue`, `Thread` and fiber storage, one per line. `cruby-3.4.12.txt` and `jruby-b88a757650dc.txt` are the outputs; diff them.

## Differences

| Call | CRuby 3.4.12 | JRuby | Finding |
|---|---|---|---|
| `m.sleep(t)` timing out | nil | `0` | #11 |
| `cv.wait(m, t)` | the `m.sleep` result: nil on timeout, seconds when woken | `self` always | #11 |
| `m.sleep(t)` with `t` under 1ms | releases and retakes the mutex | returns without releasing it | #12 |
| `m.synchronize` without a block | `ThreadError: must be called with a block` | `LocalJumpError: no block given` | minor |
| `ClosedQueueError.name` | `ClosedQueueError` | `Thread::Queue::ClosedQueueError` | minor |
| `m.unlock` errors | "Attempt to unlock a mutex which is not locked" / "... locked by another thread/fiber" | "Mutex is not locked" / "Mutex is not owned by calling thread" | message only |
| `IO#wait_priority` | defined in core | missing (`NoMethodError`) | minor |
| `Refinement#instance_methods(false)` | lists the refined methods | `[]` | #20 (the methods are private) |
| `Fiber.new(storage: 1)` | "storage must be a hash" | "storage must be a Hash" | message only |

`sleep_result_repro.rb` shows #11 and #12. The `Mutex#sleep` and `ConditionVariable#wait` specs in ruby/spec have no example for the timeout result.
