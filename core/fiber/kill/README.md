# Fiber#kill

Model: `FiberKill.tla`. Pinned to jruby/jruby `b88a757650dc`.

Each JRuby fiber runs on its own Java thread and waits in `FiberQueue.pop` until another fiber pushes to its queue. A push hands over control. `Fiber#kill` must keep the rule that only one fiber of a Ruby thread runs at a time, as CRuby's `fiber_raise` does.

Two scenarios:

- `fromChild`: Root resumes P, P resumes C, and C calls `P.kill`. C may rescue the RuntimeError it gets.
- `suspended`: Root resumes P, P yields, and Root calls `P.kill`.

`Version` selects the kill code: `current`, `noForward` (before `b227af95e9`) or `noWait` (before `cc4e478710`).

## Actions

| Action | Java |
|---|---|
| `Switch` | `ThreadFiber.exchangeWithFiber`: `FiberQueue.push`, then `pop` |
| `RootResumeP`, `PResumeC`, `RootWaitP`, `PWaitC` | `ThreadFiber.resume`: sets `prev` and `resumingFiber`, clears both in `finally` |
| `PYield`, `PWaitY` | `ThreadFiber.yield` → `exchangeWithPrevFiber` |
| `AfterWait` | `exchangeWithFiber` after `pop`: `killed` check (`FiberKill`), or `raised(result)` |
| `CKillP` (current) | `ThreadFiber.kill`: `killed = true`, forward through `resumingFiber`; here that is C itself, so `RubyKernel.raise` |
| `RootKillP` (current) | `ThreadFiber.kill` → `switchToRaise` with `FiberKill`, waits for the result |
| `EndFiber` | `createThread`: `catch (FiberKill)` / `RaiseException`, `pushToReturnFiber` |

## Properties

- `OneRunning`: only the fiber that has control runs Ruby code.
- `PushesFit`: no push finds a full slot or a dead fiber ("fiber queue full", "queue shut down").
- `KillWaits`: `kill` returns after the killed fiber is dead.
- `KilledQuietly`: in `fromChild`, Root's `resume` returns nil, not an exception.
- `Terminates`: Root finishes and P dies.

## Configs

| Config | Expect | Meaning |
|---|---|---|
| `FiberKill.cfg` | pass | `fromChild`, current code |
| `suspended.cfg` | pass | `suspended`, current code |
| `before_b227af95e9.cfg` | fail `OneRunning` | Replay: the kill was pushed onto P while P waited for C, so P woke up and unwound while C still ran (PR #10062) |
| `before_cc4e478710.cfg` | fail `KillWaits` | Replay: `kill` returned while P still ran its ensure blocks |

## Findings

Both are fixed. The Ruby tests are in `spec/ruby/core/fiber/kill_spec.rb`:

- `b227af95e9`: "kills a resumed fiber from a child", and "raises RuntimeError in a child that kills its resuming parent, and the parent dies when the child returns".
- `cc4e478710`: "executes the ensure block", and "finishes the ensure block when the ensure kills a non-resumed fiber".

All 9 examples pass on `b88a757650dc`, with no tags.

## Not modelled

- `Fiber#transfer`. `returnFiber` is reduced to `prev`, without the walk down the root fiber's resume chain.
- Resume chains deeper than three fibers, where the kill is forwarded more than once.
- Killing an unborn fiber, a fiber killing itself, and a second kill.
- `Thread#kill` and `Thread#raise` during a fiber kill (see `core/thread/fiber_interrupt`), and the finalizer.
- The backtrace of the forwarded RuntimeError (it gets the killer's, an open difference from CRuby that is not about concurrency).

## Self kill (finding #10, not modelled)

`self_kill_repro.rb`: `Fiber#kill` on the current fiber throws `FiberKill` before setting `killed`. A `kill` in the same fiber's `ensure` throws again and skips the rest of the `ensure`; CRuby returns `false` there. Found by `core/fiber/fuzz`.
