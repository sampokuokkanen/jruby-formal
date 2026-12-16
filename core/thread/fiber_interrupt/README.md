# Thread#raise into a thread that switches fibers

Model: `FiberInterrupt.tla`. Pinned to jruby/jruby `b88a757650dc`. The design comes from `03483f8bf4` "Only the running fiber takes a thread's interrupts" (part of #10028).

In JRuby, each fiber runs on its own Java thread. Fibers hand control to each other through `FiberQueue`, a queue with one slot. The root fiber R runs on the thread's own `RubyThread` T, and a child fiber F runs on a `RubyThread` of its own. `Thread#raise` and `Thread#kill` queue on T. As in CRuby (`th->ec`), only the fiber that has control may take them.

The model has R resume F and F yield back, forever, while another thread calls `Thread#raise` on T. A fiber that takes the raise rescues it and keeps switching.

## Actions

| Action | Java |
|---|---|
| `Work` | Ruby code between switches. A checkpoint polls only when `ThreadContext.pendingEvents` is set |
| `Push` | `ThreadFiber.exchangeWithFiber`: `FiberQueue.push` to the other fiber |
| `Pop` | `FiberQueue.pop` via `RubyThread.executeTaskUnchecked`: `take`, retried on `InterruptedException`, no interrupt check |
| `SetRun` | `exchangeWithFiber`: `setRunningFiberThread` |
| `PollR` | `RubyThread.pollThreadEvents` on T: `Thread.interrupted()`, `getInterrupts`, `pendingInterruptDeque` |
| `PollOwn`, `OwnerRead`, `OwnerPoll` | `pollThreadEvents` on F: its own interrupts, then T's if `fiberOwner()` (T's `running()` is F) |
| Raiser | `RubyThread.genericRaise`: `pendingInterruptEnqueue`, then `interrupt()`: `setInterrupt`, `running().interrupt()`, `unblockFunc.wakeup`, `pendingEvents` |
| `PrePoll` | Mutation only: the poll before blocking that `executeTask` does |

## Properties

- `TakeWithControl`: only the fiber that has control takes the raise.
- `OneRunning`: only the fiber that has control runs Ruby code.
- `NoFullPush`: a push never finds the other fiber's slot full ("fiber queue full").
- `Delivered`: the raise is taken in the end.

## Configs

| Config | Expect | Meaning |
|---|---|---|
| `FiberInterrupt.cfg` | pass | One raise |
| `mutation_pop_polls.cfg` | fail `TakeWithControl` | A fiber waiting in `pop` polls T's interrupts. This is a mutation that shows the property can fail, not a replay of a bug |

Checked by hand as well: both R and F can take the raise (so the pass is not trivial), and the safety properties hold with two raises.

## Findings

None. `raise_stress.rb` runs the same scenario in Ruby: `Thread#raise` into a thread switching fibers, checking that the root fiber does not move while the child handles the raise. It found no failure in 45 seconds, with about 60000 raises landing in the fiber.

## Not modelled

- Java memory model. TLC explores sequentially consistent interleavings. The fields involved are volatile or use atomic updaters.
- `handle_interrupt` masks and `pendingInterruptQueueChecked`. All fibers share the masks on T.
- Liveness with more than one raise. `getInterrupts` clears the flag and only one raise is taken, so a second queued raise waits for the next interrupt or blocking call. CRuby's `rb_threadptr_execute_interrupts` does the same.
- `Thread#kill`, fiber termination (`pushToReturnFiber`), `Fiber#kill`, transfer, the finalizer, blocking operations inside a fiber, and the fiber scheduler.
