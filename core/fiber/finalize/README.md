# Abandoned fibers: Enumerator#rewind and GC

Model: `FiberFinalize.tla`. Pinned to jruby/jruby `b88a757650dc`.

A fiber F of Ruby thread T is suspended in `Fiber.yield` inside a block with an `ensure` clause, and then abandoned:

- `rewind`: `Enumerator#rewind` (`core/src/main/ruby/jruby/kernel/enumerator.rb`, `FiberGenerator#rewind`) calls `F.__finalize__`.
- `gc`: F becomes unreachable, and the JVM finalizer thread calls `ThreadFiber.finalize`.

Both go through `ThreadFiber.doFinalize`. It shuts F's queue down, queues a kill on F's `RubyThread` (`dieFromFinalizer`) and interrupts it, then returns. F's Java thread wakes in `FiberQueue.pop`, takes the kill and unwinds through its `ensure` clauses while T goes on. Inside them, `Thread.current` is T.

CRuby never runs those clauses. `enumerator_rewind` sets `e->fib = 0`, and a fiber freed by GC is not resumed.

## Actions

| Action | Java |
|---|---|
| `DoFinalize` | `ThreadFiber.doFinalize`: `queue.shutdown()`, `thread.dieFromFinalizer()`, `thread.interrupt()` |
| `TRewind` (current) | `FiberGenerator#rewind` → `__finalize__`, then returns |
| `TRewind` (waits) | Possible fix: switch in with a kill and wait, like `ThreadFiber.kill` → `switchToRaise` |
| `G` | JVM finalizer thread → `ThreadFiber.finalize` → `doFinalize` |
| `FPop`, `FPoll` | `FiberQueue.pop`: `InterruptedException`, `isShutdown`, `pollThreadEvents` takes the kill (`toKill`) |
| `FEnsure` | `ThreadKill` unwinds through the fiber's `ensure` clauses; `createThread` sees `tf.data == null` and ends quietly |

## Properties

- `OneRunning`: only one of T's fibers runs Ruby code at a time.
- `ThreadEnds`: the abandoned fiber's Java thread ends.

## Configs

| Config | Expect | Meaning |
|---|---|---|
| `rewind.cfg` | fail `OneRunning` | Open: ensure clauses run beside T after `rewind` |
| `gc.cfg` | fail `OneRunning` | Open: ensure clauses run beside T after GC |
| `rewind_waits.cfg` | pass | Possible fix for `rewind` |
| `threads_end.cfg` | pass | The Java thread does end |

## Findings

Open, both reproduced on `b88a757650dc`:

- `rewind_repro.rb`: JRuby logs `[:after_rewind, [:ensure_start, true], :ensure_end]`, so the ensure clause starts after `rewind` returned and runs while the main thread sleeps. CRuby 3.4.12 logs `[:after_rewind]`.
- `gc_repro.rb`: all 20 collected fibers ran their ensure clause, each with `Thread.current` the main thread. CRuby 3.4.12: none.

A repro must not keep the fiber in a local variable that its own block can see, or the fiber's thread keeps it reachable and it is never collected.

## Fix direction, not decided

- `rewind`: switch in and wait, as `rewind_waits.cfg` shows. The ensure clauses still run, unlike CRuby, but on T's turn.
- GC: the owner thread cannot be asked to wait. Either the clauses must not run (the Java thread has to end without unwinding Ruby code), or they must run on the owner thread later. Not modelled.

## Not modelled

- What the ensure clauses do: locks they release, `Fiber.yield` inside them ("dead fiber yielded"), or blocking calls.
- The blocking-count changes the dying fiber makes on T (`incrementBlocking` and `decrementBlocking` in `exchangeWithFiber` and `createThread`).
- Thread#raise into T while this happens.
