# Closing an IO while other threads use it

No model. Threads only, no scheduler (scheduler side: #14).

- `close_while_blocked.rb`: one thread blocks in read, gets, readpartial, sysread, each_line, wait_readable, select, write to a full pipe, recv, accept, recvfrom, read_nonblock + wait_readable loop; another thread closes the IO. Output `cruby-4.0.10.txt` vs `jruby.txt`. All get `IOError: stream closed in another thread` within 0.2 s except:
  - `IO.select` (finding #27): JRuby never wakes.
  - write to a full pipe: JRuby says `closed stream` instead of `stream closed in another thread`. Message only.
- `select_close_repro.rb` (finding #27): pipe, UNIX socket and TCP server. CRuby `Errno::EBADF` after 0.2 s; JRuby still blocked after 8 s, or `nil` when a 5 s timeout ends. `SelectExecutor` does not register the thread with `OpenFile.addBlockingThread`, so `close` (`interruptBlockingThreads`) cannot interrupt it, and closing a channel does not wake a Java `Selector`. `IO#wait_readable` registers (`RubyThread.java:2724`) and works.

**Correction:** #27 is withdrawn. CRuby on Linux (3.4.13 and 4.1-dev, docker `rubylang/ruby:master-resolute`) also blocks forever in `IO.select` when another thread closes the IO. The `EBADF` from CRuby 4.0.10 on macOS comes from Darwin's `select(2)`; CRuby's close only interrupts registered blocking operations (`rb_thread_io_close_interrupt`), and multi-fd select does not register. `select_close_wakeup.patch` makes JRuby raise `EBADF` on every platform (registration in `OpenFile`, wakeup after `cleanup`) if that is ever wanted.

`select_spurious_wakeup_repro.rb` (finding #31): `Thread#run` on a thread in `IO.select([r], nil, nil, 1.5)` makes JRuby return `nil` after 0.2 s, and `IO.select([r])` with no timeout returns `nil` too. CRuby 4.0.10 (macOS) and 4.1-dev (Linux docker) keep waiting.
