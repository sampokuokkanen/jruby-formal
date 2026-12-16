#!/bin/bash
# Writing to $stdout after the reader closed the pipe. CRuby (io.c rb_sys_fail_on_write) tags the
# Errno::EPIPE from STDOUT (FMODE_SIGNAL_ON_EPIPE) with signo SIGPIPE, so at top level the process
# ends by SIGPIPE: status 141, nothing on stderr. JRuby prints the Errno::EPIPE backtrace, status 1.
#   core/io/stdout_epipe/epipe_repro.sh RUBY...
for r in "$@"; do
  "$r" -e '$stdout.sync = true; p 1; sleep 0.3; p 2' 2>/tmp/epipe_err.$$ | head -1 >/dev/null
  echo "$r: status=${PIPESTATUS[0]} stderr_lines=$(wc -l < /tmp/epipe_err.$$ | tr -d ' ')"
done
rm -f /tmp/epipe_err.$$
