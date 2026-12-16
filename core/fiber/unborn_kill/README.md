# Fiber#kill of an unborn fiber from another thread

Model: `UnbornKill.tla`. Pinned to jruby/jruby `b88a757650dc`.

Ruby thread T creates fiber F. Another Ruby thread X calls `F.kill` before F has run. `ThreadFiber.kill` checks for "fiber called across threads" only when the fiber has started, and it kills an unborn fiber by switching into it (`exchangeWithFiber` with a `FiberKill` request). So X hands control to a fiber that belongs to T.

CRuby's `rb_fiber_m_kill` marks a created fiber terminated without switching into it, under the GVL. A later `resume` from T raises "dead fiber called".

## Actions

| Action | Java |
|---|---|
| `TResume`, `TPush`, `TWait` | `ThreadFiber.resume`: `alive()` and double-resume checks, `prev = current`, `exchangeWithFiber` |
| `XKill`, `XPush`, `XWait` | `ThreadFiber.kill`: `killed = true`, unborn branch sets `prev` and calls `exchangeWithFiber(..., false)` |
| `FPop` | `createThread`: first `pop`, `started = true`, `data.parent.setRunningFiberThread(rubyThread)` |
| `FRun`, `FHandBack` | block ran, `tf.thread = null`, `pushToReturnFiber`, `queue.shutdown()` |
| `FShutdown`, `FKilledPush` | `FiberKill`: inner `finally` shuts the queue down, `catch (FiberKill)` pushes nil to `prev` |
| `PushResult` | `FiberQueue.push`: `getQueueSafe` ("queue shut down"), `offer` ("fiber queue full") |

## Properties

- `TRunsItself`: once F is dead and T is not switched away, `T.runningFiberThread` is T's root fiber again. Fiber locals (`Thread#[]`) and `Thread#interrupt` go through `running()`.
- `NoQueueError`: neither `resume` nor `kill` fails with a queue error.
- `BothReturn`: `resume` and `kill` both return.

## Configs

| Config | Expect | Meaning |
|---|---|---|
| `locals.cfg` | fail `TRunsItself` | X kills F, T never resumes it. F's thread sets T's running fiber to F and dies |
| `queue_error.cfg` | fail `NoQueueError` | T's start and X's kill race for F's one-slot queue |
| `hang.cfg` | fail `BothReturn` | F takes X's kill and dies; T's start stays in the dead queue and T waits forever |

## Findings

All open, all reproduced in Ruby on `b88a757650dc`:

- `locals_repro.rb`: after X kills T's unborn fiber, `Thread.current[:k]` in T returns nil. CRuby 3.4.12 returns the value. Fails every run.
- `race_repro.rb 2000`: 27 hangs, 12 "fiber queue full", 11 "queue shut down". CRuby 3.4.12: none. JRuby also gave 5 "fiber called across threads". Those can be correct: CRuby raises the same once the fiber has started, and the GVL makes that window small.

## Not modelled

- The fix. A likely direction is to follow CRuby: an unborn fiber killed from anywhere is marked dead without switching in, and its Java thread is told to shut down without touching T.
- `Fiber#raise` and `Fiber#resume` from other threads on an unborn fiber (they check `parent`).
- Thread#raise into T while this happens (see `core/thread/fiber_interrupt`).
