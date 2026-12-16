# EPIPE on STDOUT

No model. Finding #26. `epipe_repro.sh`: `ruby script | head -1`, where the script keeps writing.

CRuby opens STDOUT with `FMODE_SIGNAL_ON_EPIPE`; `rb_sys_fail_on_write` sets `signo` = SIGPIPE on the `Errno::EPIPE`, and the top-level error handler treats it like the signal: exit status 141, no message. A `rescue` in the script still sees `Errno::EPIPE`. JRuby prints `Errno::EPIPE: Broken pipe` with a backtrace and exits 1, so `jruby script | head` is noisy where `ruby script | head` is quiet.

Related but different: jruby/jruby#5003 (closed, Java noise from `IO.copy_stream` on a broken pipe).
