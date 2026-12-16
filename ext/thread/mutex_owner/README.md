# Mutex owner across Mutex#sleep

Model: `MutexOwner.tla`. Pinned to jruby/jruby `b88a757650dc`.

JRuby's `Mutex` is a `ReentrantLock` plus two fields, `lockingThread` and `lockingFiber`, naming the Ruby thread and fiber that hold it. `Mutex#lock` reads them to raise "deadlock; lock already owned by another fiber belonging to the same thread" rather than block forever, as CRuby's `rb_mutex_lock` does. Nothing else reads them.

`MutexLock.unlock` clears the fields. Without a fiber scheduler, `Mutex#sleep` waits through `RubyThread.sleep(lock)`, which is `Condition.await`. `await` releases and retakes the `ReentrantLock` directly, without `unlock` or `lock`, so it neither clears nor sets the fields. If another thread locks and unlocks the mutex during the sleep, its unlock clears the fields, and they stay empty after the sleeper wakes up holding the lock. `ConditionVariable#wait` calls `Mutex#sleep`, and the signalling thread normally holds the mutex, so there this is the usual case.

The scheduler path already sets the fields again after sleeping (`Mutex.relock`).

## Actions

| Action | Java |
|---|---|
| `Acquire` | `Mutex.lock`: lock, `pollThreadEvents`, then set `lockingThread`, `lockingFiber` |
| `Release` | `MutexLock.unlock`: clear the fields, `super.unlock()` |
| A `sleep`, `wake` | `Mutex.sleep` → `RubyThread.sleep(lock)` → `Condition.await` |
| R `lock` | `Mutex.lock`: `lockingThread == parentThread && lockingFiber != current` → `ThreadError`, else `lockInterruptibly` |

## Properties

- `OwnerKnown`: while fiber A holds the lock after its sleep, the fields name A.
- `RGetsDeadlockError`: the root fiber's `lock` raises the deadlock error rather than block.

## Configs

| Config | Expect | Meaning |
|---|---|---|
| `MutexOwner.cfg` | pass | Nobody else locks during the sleep |
| `sleep_contended.cfg` | fail `OwnerKnown` | Open: thread X locks during the sleep |
| `sleep_contended_hang.cfg` | fail `RGetsDeadlockError` | Open: so the root fiber blocks forever |
| `fixed.cfg` | pass | Possible fix: `sleep` sets the fields again after `await` |

## Findings

Open, reproduced on `b88a757650dc`. The root fiber's `m.lock` hangs on JRuby, and CRuby 3.4.12 raises the `ThreadError`, in both:

- `sleep_repro.rb`: with `alone` as the argument nobody else locks, and JRuby raises correctly.
- `cv_repro.rb`: the same through `ConditionVariable#wait` and `signal`.

## Not modelled

- Timed sleeps that wake by timeout, and interrupts during the sleep.
- The fiber scheduler path, and its lost wakeup that CRuby shares (see FINDINGS.md).
- `awaitingThreads` and the 1 ms polling of scheduler waiters during a thread's sleep.
