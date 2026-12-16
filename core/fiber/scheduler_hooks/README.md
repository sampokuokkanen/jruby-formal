# Fiber scheduler hooks

Not a TLA+ model. `hooks.rb` runs about 30 blocking operations inside `Fiber.schedule`, using CRuby's own test scheduler (`scheduler.rb`, from ruby_4_0 `0e9a0ad996`) with every hook it defines wrapped to log its call. `cruby-4.0.10.txt` and `jruby-b88a757650dc.txt` are the outputs (`process_wait` pids differ).

```
ruby hooks.rb [SCENARIO]
```

## Differences

| Scenario | CRuby 4.0.10 | JRuby | Finding |
|---|---|---|---|
| `cv` | `unblock(Mutex, fiber)`: the blocker is the mutex (`sync_waiter.self`) | `unblock(ConditionVariable, fiber)` | #14 |
| `cv_timeout` | `cv.wait` returns the sleep result | returns `self` | #11 |
| `pipe`, `pipe_buffer`, `backtick` | `IO#close` in a scheduled fiber calls `io_close(fd)` | never calls `io_close` | #14 |
| `backtick` | `io_wait` on the pipe, then `process_wait` | no hooks: the whole thread blocks | #14 |
| `io_close_wakes_reader` | close interrupts the reader (`fiber_interrupt`) and waits for it to leave (`kernel_sleep`/`block` until `unblock(IO, fiber)`), then `io_close` | one `fiber_interrupt`, no wait, no `io_close` | #14 |
| `file_read`, `file_pread`, `file_write`, `copy_stream` | file IO runs through `blocking_operation_wait` | no hook | #14 |
| `popen` | `io_wait`, `io_close`, `process_wait` | only `io_wait` | #14 |
| `detach` | `Process.detach(pid).value` blocks on `block(Process::Waiter)` | no hook | #14 |
| `sysread`, `unix_pair` (`recv`) | `io_wait` | HANG | #15 |

Writing the logging wrapper as a prepended `define_method` with `super` found #13: JRuby calls `process_wait`, `io_select`, `io_read` and the other hooks it reaches through `Helpers.invokeChecked` by name with the receiver's class as frame class, so `super` raises `NoMethodError`. The wrapper now uses `instance_method` + `bind_call`.

## Blocking sweeps

`blocking_sweep.rb` runs 27 read calls on an empty pipe, UNIX, TCP and UDP socket inside a scheduled fiber, with a second fiber writing. `blocking_sweep_write.rb` does the same for writes into a full buffer. `sweep-*.txt` are the read outputs.

- JRuby hangs on `sysread` (pipe, UNIX, TCP) and `recv`/`recvfrom` (UNIX, TCP, UDP): finding #15, `sysread_recv_repro.rb`. `read`, `readpartial`, `gets`, `getc`, `getbyte`, `read_nonblock` go through the scheduler.
- `recvmsg` is `NotImplementedError` on JRuby.
- Writes: `syswrite` and `send` raise `Errno::EAGAIN`. Not scheduler-specific: finding #16, `core/io/nonblock_write/eagain_repro.rb`.

`blocking_sweep2.rb` (37 calls: accept variants, `$stdin`, process waits, `popen`, `Open3`, cross-thread Queue/CV, `Addrinfo#connect`): `sweep2-*.txt`.

- `Socket#recv` on a raw `Socket` hangs too (#15).
- `Socket#accept`/`sysaccept` on a listening `Socket`: JRuby's documented "use ServerSocket for servers" limitation.
- `IO#wait_priority` does not exist on JRuby (CRuby has it in core). Minor.
- Everything else completes on both. This sweep only catches calls that wait on the other fiber; process waits and backticks that block the thread without a hook show up in the hook diff (#14), not here.

`ssl_sweep.rb`: `SSLSocket#read`, `readpartial`, `sysread`, `gets` hang on JRuby (jruby-openssl 0.19.5), CRuby returns. The open jruby-openssl #380 (branch `ssl-socket-fiber-scheduler`) sends every `waitSelect`, reads included, through `io_wait`; not run against this sweep yet.
