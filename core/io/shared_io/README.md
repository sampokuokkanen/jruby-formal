# Threads sharing one IO

No model. `shared_io_stress.rb`: 8 threads x 2000 lines to one pipe or one File; output `cruby-4.0.10.txt` vs `jruby.txt`.

- Finding #28: with `sync = true`, CRuby never tears lines from `puts`, `write(s, "\n")` or `print(s, "\n")`: `rb_io_puts` passes the line and the newline to `rb_io_writev`, and sync writes run under `fptr->write_lock`. JRuby writes each piece separately (`RubyIO#write(IRubyObject[])` loops, `puts` writes the separator after the line), so other threads' writes get in between: 200 to 1700 torn lines of 16000 per case, files in append mode too. `stdout_puts_repro.rb`: `$stdout`, CRuby 0 bad lines, JRuby about 2100.
- Not findings: with `sync = false` CRuby also tears a few lines; concurrent `gets` on one pipe loses and tears lines on both Rubies; `<<` chains are two calls; `syswrite` of whole lines is clean on both.
