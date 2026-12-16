# Fiber control-flow fuzzer

Not a TLA+ model. `fiber_fuzz.rb` runs random fiber programs on two Rubies so their traces can be diffed. Each case gives the root fiber and three fibers a short script of `resume`, `transfer`, `yield`, `raise`, `kill` and `alive?`, runs it in a new thread (3s join timeout, reported as `HANG`), and prints one trace line.

```
ruby  fiber_fuzz.rb SEED COUNT > cruby.txt
jruby fiber_fuzz.rb SEED COUNT > jruby.txt
diff cruby.txt jruby.txt
ruby  fiber_fuzz.rb SEED COUNT CASE   # one case, with its script
NOKILL=1 ...                          # no kill ops
```

Pinned to jruby/jruby `b88a757650dc`, against CRuby 3.4.12.

## Results

- Without `kill` (`NOKILL=1`, seeds 2 and 3, 3000 cases): no differences apart from the message below. `resume`, `transfer`, `yield`, `raise` and the fiber that gets control when a transferred fiber ends (`returnFiber`) match CRuby.
- With `kill` (seeds 1, 4, 5, 4000 cases): every difference is one of these three:
  1. Finding #10: after a fiber kills itself, a second `kill` returns the fiber, not `false`. See `core/fiber/kill/self_kill_repro.rb`.
  2. CRuby, not JRuby: `resume` or `transfer` into a fiber that is then killed returns the last value that fiber received. CRuby's own `Fiber#kill` docs say it returns nil to that caller, which is what JRuby does. Minimal case: `f = Fiber.new { Fiber.yield; Fiber.current.kill }; f.resume; f.resume(:b)` gives `:b` on CRuby, nil on JRuby.
  3. Message: `resume` of a dead fiber says "dead fiber called"; CRuby says "attempt to resume a terminated fiber". ruby/spec accepts both.
- No hangs, and no internal errors.

# Cross-thread oracle fuzzer

`thread_fuzz.rb SEED ROUNDS [XOPS]`. Cross-thread runs are not deterministic, so this one checks oracles instead of diffing. Thread T runs a random fiber script; after every switch each fiber checks `Thread.current`, `Fiber.current`, its fiber local (`Thread#[]`) and its `Fiber[]` storage. Thread X meanwhile runs `Thread#raise` (`raise`), `Thread#kill` (`tkill`) on T, or calls `resume`, `transfer`, `Fiber#raise` (`fraise`), `kill`, `alive?` on T's fibers. Any `FiberError` is accepted (both Rubies check fiber state before the thread). Other exceptions, broken checks and hangs (3s) are anomalies. `PRESTART=1` starts every fiber before X begins.

Results (5000+ rounds each way, CRuby 3.4.12 reports none in all of them):

- With `kill` and unborn fibers: JRuby loses fiber locals, raises "fiber queue full", hangs. All of this is known #2 and #3 (cross-thread kill of an unborn fiber).
- `PRESTART=1` with `kill`, and every run with `raise`, `tkill`, `resume`, `transfer`, `fraise`: no anomalies.

Also checked, the same on both Rubies:

- `thread_end_ensure.rb`: a suspended fiber's `ensure` does not run when its thread ends, is killed, or dies by exception.
- `fiber_thread_leak.rb` (JRuby only): no fiber Java threads stay alive after 400 owner threads die, with fibers left suspended in yield and transfer.
