# Queue zero timeouts and SizedQueue#max= shrink

Model: `QueueTimeout.tla`. Pinned to jruby/jruby `b88a757650dc`.

CRuby's `queue_do_pop` and `rb_szqueue_push` (thread_sync.c) return nil at once for `timeout: 0` when the queue is empty or full, and treat `len >= max` as full. Under the GVL the check and the take are one step.

JRuby's `Queue#pop(timeout: 0)` and `SizedQueue#push(x, timeout: 0)` test `count` once, without a lock. If the queue looks ready, `timeoutNS` stays 0, and 0 means "no timeout", so the call runs the untimed `BLOCKING_TAKE_TASK` or `blockingPutTask`. If another thread takes the item or the slot first, the call waits forever.

`SizedQueue#max=` may shrink the max below the current length. `offerInternal` (both overloads) and the timeout-0 shortcut test `count == capacity`, so with more items than the max they see room and enqueue. `putInternal` tests `count >= capacity`, so `push(x, timeout: 0)` passes the shortcut and then waits forever. `clearInternal` signals `notFull` only if the old count equals `capacity`, so after a shrink a thread blocked in `push` sleeps on after `clear` empties the queue. CRuby's `clear` wakes every pusher.

## Actions

| Action | Java |
|---|---|
| `ZCheckRace` | `Queue.pop(ctx, opts)` / `SizedQueue.push(ctx, x, opts)`: `timeoutNS == 0 && count.get() == 0` (push: `== capacity`), then `popCommon` / `pushCommon` |
| `ZTask` | `takeInternal` / `putInternal`: `while (count == 0) notEmpty.await()` |
| `OTake` | the other thread's plain `pop` / `push` |
| `ZCheckShrink` | `offerInternal`, the timeout-0 shortcut, `offerInternal(timeout)` |
| `ZPutInternal` | `blockingPutTask` → `putInternal`: `while (count >= capacity) notFull.await()` |
| `ZWake` | `notFull.await` returns after a signal |
| `OClear` | `clearInternal`: `if (count.getAndSet(0) == capacity) notFull.signal()` |

## Properties

- `NeverWaits`: a zero-timeout call never sits in an untimed wait.
- `NoOverfill`: a push never enqueues while `count >= capacity`.
- `PusherReturns`: in the `clear` scenario, the blocked push returns once the queue is empty.

## Configs

| Config | Expect | Meaning |
|---|---|---|
| `pop_zero.cfg` | fail `NeverWaits` | Open: `pop(timeout: 0)` loses the last item to another `pop` |
| `push_zero.cfg` | fail `NeverWaits` | Open: `push(x, timeout: 0)` loses the last slot to another `push` |
| `shrink_nonblock.cfg` | fail `NoOverfill` | Open: `push(x, true)` after a shrink |
| `shrink_timed.cfg` | fail `NoOverfill` | Open: `push(x, timeout: t)` after a shrink |
| `shrink_zero.cfg` | fail `NeverWaits` | Open: `push(x, timeout: 0)` after a shrink |
| `clear_shrink.cfg` | fail `PusherReturns` | Open: `clear` after a shrink leaves a blocked `push` asleep |
| `fixed_*.cfg` | pass | Possible fix: a zero timeout polls once under the lock (`pollInternal` / `offerInternal`), every full test is `>=`, and `clear` signals when the old count is `>= capacity` |

## Findings

Open, reproduced on `b88a757650dc` against CRuby 3.4.12:

- `timeout_zero_repro.rb pop|push [rounds]`: JRuby pop 23 and 49 hangs, push 24 hangs in 2000 rounds. CRuby none.
- `max_shrink_repro.rb`: one thread. JRuby `push(x, true)` and `push(x, timeout: 0.1)` grow the queue to 4, `push(x, timeout: 0)` hangs. CRuby raises "queue full", returns nil, returns nil.
- `clear_shrink_repro.rb`: JRuby's blocked `push` is still asleep 2s after `clear`. CRuby pushes.

The scheduler path (`schedulerPush`) also starts with `offerInternal`, so the shrink bug reaches it too.
