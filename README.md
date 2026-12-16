# jruby-formal

TLA+ models of concurrent designs in JRuby, checked with TLC. The idea and layout come from [rails-formal](https://github.com/rafaelfranca/rails-formal).

JRuby runs Ruby threads in parallel, without a GVL. Code that is safe in CRuby because the GVL serializes it can race in JRuby. These models explore those interleavings.

## Bugs found

30 open JRuby bugs, each reproduced with a Ruby script and compared with CRuby 4.0.10 (and 3.4.12). Details, Java causes and possible fixes are in [FINDINGS.md](FINDINGS.md). JRuby: master at `RUBY_VERSION` 4.0.9.

**Threads, fibers and the scheduler**

| # | Bug | Where |
|---|---|---|
| 2 | Killing another thread's unborn fiber breaks that thread's fiber locals | [core/fiber/unborn_kill](core/fiber/unborn_kill) |
| 3 | Resuming an unborn fiber while another thread kills it: "fiber queue full", queue errors or a hang | [core/fiber/unborn_kill](core/fiber/unborn_kill) |
| 4 | `Enumerator#rewind` runs the abandoned iteration's `ensure` on another Java thread, beside the caller | [core/fiber/finalize](core/fiber/finalize) |
| 5 | A suspended fiber collected by the GC runs its `ensure` beside the owner thread | [core/fiber/finalize](core/fiber/finalize) |
| 10 | `Fiber#kill` of the current fiber inside its own `ensure` skips the rest of the `ensure` | [core/fiber/fuzz](core/fiber/fuzz) |
| 14 | Fiber scheduler hook gaps: no `io_close`, backticks bypass hooks, `close` does not wait for readers, and more | [core/fiber/scheduler_hooks](core/fiber/scheduler_hooks) |
| 15 | Under a scheduler, `sysread`, `recv` and `recvfrom` block the thread instead of calling `io_wait` | [core/fiber/scheduler_hooks](core/fiber/scheduler_hooks) |
| 23 | Process exit hangs if a killed thread is still blocked in `ensure` | [core/thread/exit_teardown](core/thread/exit_teardown) |
| 25 | `Thread#join(0)` on a thread that died with an exception does not re-raise it | [core/thread/exceptions](core/thread/exceptions) |
| 29 | `Enumerator#next` from several threads delivers the same element twice | [core/enumerator/external_threads](core/enumerator/external_threads) |
| 30 | `trap` handlers run on JVM signal threads, concurrently with the main thread and each other | [core/runtime/signals](core/runtime/signals) |

**Mutex, ConditionVariable, Queue**

| # | Bug | Where |
|---|---|---|
| 6 | `Mutex#sleep` / `ConditionVariable#wait` skip the owner bookkeeping; a contended relock can hang | [ext/thread/mutex_owner](ext/thread/mutex_owner) |
| 7 | `Queue#pop(timeout: 0)` and `SizedQueue#push(x, timeout: 0)` can block forever | [ext/thread/queue_timeout](ext/thread/queue_timeout) |
| 8 | After `SizedQueue#max=` shrinks, `push` overfills the queue and `timeout: 0` hangs | [ext/thread/queue_timeout](ext/thread/queue_timeout) |
| 9 | After a shrink, `SizedQueue#clear` does not wake a blocked `push` | [ext/thread/queue_timeout](ext/thread/queue_timeout) |
| 11 | `Mutex#sleep(t)` returns elapsed seconds on timeout (CRuby: `nil`); `ConditionVariable#wait` returns `self` | [ext/thread/api_probe](ext/thread/api_probe) |
| 12 | `Mutex#sleep(t)` under 1 ms never releases the mutex | [ext/thread/api_probe](ext/thread/api_probe) |

**Classes, modules and dispatch**

| # | Bug | Where |
|---|---|---|
| 1 | `define_method` during a class's first `prepend` shadows the prepended module, or raises a Java NullPointerException | [core/module/prepend_origin](core/module/prepend_origin) |
| 13 | By-name checked calls (`rb_check_funcall`) break `super` from `define_method` in a prepended module | [core/dispatch/check_funcall_super](core/dispatch/check_funcall_super) |
| 17 | Two threads creating an object's singleton class at once: methods and `extend`s get lost | [core/runtime/shared_state](core/runtime/shared_state) |
| 19 | Concurrent `refine` of one class creates duplicate refinements; some methods are never active | [core/module/refine_race](core/module/refine_race) |
| 20 | Methods in a `refine` block written at the top level come out private | [core/module/refine_race](core/module/refine_race) |
| 21 | Compiled class and module bodies get swapped backtrace labels (`<module:Foo>` for a class) | [core/backtrace/labels](core/backtrace/labels) |
| 22 | `module_function` + `define_method` leaves the instance method publicly callable | [core/module/visibility](core/module/visibility) |

**IO, process and runtime**

| # | Bug | Where |
|---|---|---|
| 16 | After `write_nonblock`, `syswrite` and `send` raise `EAGAIN` instead of waiting | [core/io/nonblock_write](core/io/nonblock_write) |
| 18 | Concurrent `ObjectSpace.define_finalizer` on one object loses finalizers | [core/runtime/finalizer](core/runtime/finalizer) |
| 24 | `trap("EXIT")` runs after `at_exit` and finalizers; CRuby runs it before `at_exit` | [core/runtime/exit_paths](core/runtime/exit_paths) |
| 26 | `jruby script \| head` prints an `Errno::EPIPE` backtrace and exits 1; CRuby exits quietly with 141 | [core/io/stdout_epipe](core/io/stdout_epipe) |
| 28 | `puts` from several threads on one IO tears lines | [core/io/shared_io](core/io/shared_io) |
| 31 | `Thread#run` makes a waiting `IO.select` return `nil` early | [core/io/close_race](core/io/close_race) |

#27 was withdrawn: CRuby on Linux behaves the same. Candidates, known gaps and behavior that matches CRuby are listed in FINDINGS.md too.

## Rules

- A model describes a design, not the Java code. Each model lists the Java methods its actions stand for and the jruby/jruby commit it was written against.
- A finding counts only when a Ruby test reproduces it on real JRuby. TLC finds candidates. The test confirms them.
- Fixed findings stay as `before_<issue>.cfg` replays that are expected to fail.
- Open findings have configs that are expected to fail until JRuby is fixed.

## Running

Get `tla2tools.jar` from the [TLA+ releases](https://github.com/tlaplus/tlaplus/releases) and put it at `~/.cache/tlaplus/tla2tools.jar`, or set `TLA2TOOLS`.

```
bin/check                                         # every config
bin/check core/module/prepend_origin/define_race.cfg
```

Each `.cfg` starts with `\* expect: pass` or `\* expect: fail <Property>`. `bin/check` reports any config whose result differs.

Ruby tests run with JRuby from a jruby/jruby checkout:

```
cd ~/jruby && bin/jruby ../jruby-formal/core/module/prepend_origin/define_race_test.rb
```

## Models

Open bugs and replays are listed in [FINDINGS.md](FINDINGS.md).

Directories follow JRuby's source (`core/` for `org.jruby`, `ext/` for `org.jruby.ext`).

| Model | What | Findings |
|---|---|---|
| [core/module/prepend_origin](core/module/prepend_origin) | First `Module#prepend` racing lookup and `define_method` | jruby/jruby#10308 (fixed on branch), define race (open) |
| [core/thread/fiber_interrupt](core/thread/fiber_interrupt) | `Thread#raise` into a thread switching between two fibers | None |
| [core/fiber/kill](core/fiber/kill) | `Fiber#kill` from a child, and of a suspended fiber | Replays of `b227af95e9` and `cc4e478710` (PR #10062) |
| [core/fiber/unborn_kill](core/fiber/unborn_kill) | `Fiber#kill` of an unborn fiber from another thread | Lost fiber locals, hang, queue errors (open) |
| [core/fiber/finalize](core/fiber/finalize) | `Enumerator#rewind` and GC abandoning a suspended fiber | Ensure clauses run beside the owner thread (open) |
| [ext/thread/mutex_owner](ext/thread/mutex_owner) | `Mutex` owner fields across `Mutex#sleep` | Owner lost after a contended sleep, hang instead of deadlock error (open) |
| [ext/thread/queue_timeout](ext/thread/queue_timeout) | `Queue#pop` / `SizedQueue#push` with `timeout: 0`, and after `max=` shrinks | Zero timeout waits forever, push overfills, clear leaves pusher asleep (open) |
| [core/fiber/fuzz](core/fiber/fuzz) | Differential fuzzer (not TLA+): random resume/transfer/yield/raise/kill scripts, CRuby vs JRuby | Self-kill leaves `killed` unset (open) |
| [ext/thread/api_probe](ext/thread/api_probe) | API probe (not TLA+): return values and errors of thread sync calls, CRuby vs JRuby | `sleep`/`wait` timeout results, sub-ms sleep keeps the lock (open) |
| [core/fiber/scheduler_hooks](core/fiber/scheduler_hooks) | Hook diff (not TLA+): which scheduler hooks run for blocking operations, CRuby 4.0.10 vs JRuby | Hook gaps, sysread/recv hang the event loop (open); found the `rb_check_funcall` super bug and syswrite/send EAGAIN (open) |
| [core/runtime/shared_state](core/runtime/shared_state) | `SingletonClass.tla` plus `stress.rb` (shared runtime structures under parallel threads) | Singleton class creation race (open) |
| [core/runtime/finalizer](core/runtime/finalizer) | Concurrent `define_finalizer` (no model) | Lost finalizers (open) |
| [core/module/refine_race](core/module/refine_race) | Concurrent `refine`, `refine` from outside the module (no model) | Duplicate refinements, `send(:refine)` never active (open) |
| [core/module/visibility](core/module/visibility) | Default visibility API diffs (no model) | `module_function` + `define_method` (open) |
| [core/backtrace/labels](core/backtrace/labels) | Class/module body labels (no model) | Swapped in compiled code (open) |
| [core/thread/exit_teardown](core/thread/exit_teardown) | Exit with a killed thread still running (no model) | Exit hangs (open) |
| [core/runtime/exit_paths](core/runtime/exit_paths) | Exit ordering, `exit` from threads/fibers (no model) | `EXIT` trap order (open) |
| [core/thread/exceptions](core/thread/exceptions) | Thread exception API diff (no model) | `join(0)` skips re-raise (open) |
| [core/io/stdout_epipe](core/io/stdout_epipe) | `EPIPE` on STDOUT at top level (no model) | Noisy exit 1 instead of quiet 141 (open) |
| [core/io/close_race](core/io/close_race) | Close while other threads block on the IO (no model) | `IO.select` never woken (open) |
| [core/io/shared_io](core/io/shared_io) | Threads writing/reading one IO (no model) | Torn `puts` lines (open) |
| [core/io/file_concurrency](core/io/file_concurrency) | `EXCL`, `flock`, `Tempfile`, `mkdir_p`, rename from threads (no model) | Nothing found |
| [core/process/spawn_concurrency](core/process/spawn_concurrency) | `popen`/`capture2`/backtick/`spawn` from threads, `chdir` conflicts (no model) | Nothing found |
| [core/enumerator/external_threads](core/enumerator/external_threads) | `Enumerator#next` across threads (no model) | Duplicate elements (open) |
| [core/module/autoload_threads](core/module/autoload_threads) | Autoload touched by many threads (no model) | Candidate D only |
| [core/runtime/collections](core/runtime/collections) | `Set`/`Hash` from threads (no model) | Documented not thread-safe, not counted |
| [core/dispatch/invalidation](core/dispatch/invalidation) | Redefinition seen by hot JIT loops in other threads (no model) | Nothing found |
| [core/fiber/storage](core/fiber/storage) | `Fiber[]` storage semantics (no model) | Nothing found |
| [core/runtime/signals](core/runtime/signals) | `trap` delivery while main blocks, handler context (no model) | Handlers off main, concurrent (open, design) |
| [core/io/io_timeout](core/io/io_timeout) | `IO#timeout=` per operation (no model) | Ignored (known, PR #8662) |
| [ext/thread/fiber_queue](ext/thread/fiber_queue) | Queue/SizedQueue/CV across scheduler fibers and threads (no model) | Nothing found |

## Planned

The known `Mutex` lost wakeup (same as CRuby), `Queue`/`SizedQueue` close and cascading signals with mixed thread and scheduler waiters.
