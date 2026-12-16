# IO#timeout

No model. `per_op.rb` runs one operation per process with `timeout = 0.3`; `probe.rb` is the same set in one process, plain and under the test scheduler (it blocks on the first ignored timeout, so use `per_op.rb`).

- JRuby stores `IO#timeout` but no blocking operation reads it: `read`, `gets`, `getc`, `each_byte`, `readline`, `write`, `syswrite`, UNIX `recv`/`read`, `accept` all block forever. Only `IO#wait`/`wait_readable` fall back on it (`RubyIO.ioWait`). Known, not counted: unchecked item of the Ruby 3.2 tracker (jruby/jruby#7517) and open PR jruby/jruby#8662 "Start implementing IO#timeout".
- CRuby 4.0.10 also ignores the timeout for pipe `readpartial` and `sysread` (they block); `syswrite` to a full pipe returns a partial count. CRuby-side, not a JRuby finding.

`explicit_timeouts.rb`: timeouts passed per call (`wait_readable`, `wait`, `wait_writable`, `IO.select`, `Queue#pop`, `sleep`, `join`, `Timeout.timeout` around a read), plain and under the test scheduler. All honored on both Rubies. The connect-timeout cases use 10.255.255.1, which accepted connections on the test network, so they tested nothing; rerun on a network where that address drops packets. `sleep 0.3` returns 0 or 1 on CRuby depending on the wall-clock second boundary (`time(0)` difference), not a difference.

`connect_backlog_attempt.rb`: tried to make `connect` hang by filling a local listener's backlog. macOS resets the connection instead (CRuby: `ECONNRESET`), and JRuby's `Socket#listen` rejects plain sockets (documented: use `ServerSocket`). Connect timeouts stay untested here; they need Linux or a network that drops packets.
