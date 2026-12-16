# Which fiber scheduler hooks run, with what arguments, for common blocking operations.
# Uses CRuby's own test scheduler (scheduler.rb, ruby_4_0 0e9a0ad996) with a logging module prepended.
# Diff the output of CRuby and JRuby.   ruby hooks.rb [SCENARIO]
$stdout.sync = true
Warning[:experimental] = false
require_relative "scheduler"
require "timeout"

HOOKS = %i[timeout_after process_wait io_wait io_select io_close kernel_sleep block unblock fiber_interrupt
           address_resolve blocking_operation_wait io_read io_write io_pread io_pwrite]
LOG = []
def summ(a)
  case a
  when Integer, Symbol, true, false, nil then a.inspect
  when Float then "f"
  when String then a.size > 20 ? "str" : a.inspect
  when IO then a.class.name
  when Fiber then "fiber"
  when Thread::Mutex, Thread::Queue, Thread::SizedQueue, Thread::ConditionVariable, Thread then a.class.name.sub("Thread::", "")
  when Class then a.name
  when Exception then a.class.name
  when IO::Buffer then "buf"
  else a.class.name
  end
end
# Log through alias chains, not a prepended define_method with super: JRuby calls several hooks through
# rb_check_funcall by name, which breaks super there (finding #13). Only hooks a class defines are wrapped,
# since CRuby checks respond_to? before calling most hooks.
[Scheduler, IOBufferScheduler].each do |klass|
  HOOKS.each do |h|
    next unless klass.instance_methods(false).include?(h)
    orig = klass.instance_method(h)
    klass.define_method(h) do |*a, **kw, &b|
      LOG << "#{h}(#{a.map { summ(_1) }.join(',')}#{kw.empty? ? '' : ',' + kw.keys.join(',')}#{b ? ',&' : ''})"
      orig.bind_call(self, *a, **kw, &b)
    end
  end
end

SCEN = {}
def scen(name, sched = Scheduler, &body) = SCEN[name] = [sched, body]

scen("sleep") { Fiber.schedule { sleep 0.01 } }
scen("sleep_zero") { Fiber.schedule { sleep 0 } }
scen("mutex") do
  m = Mutex.new
  Fiber.schedule { m.synchronize { sleep 0.01 } }
  Fiber.schedule { m.synchronize { LOG << :b_in } }
end
scen("queue_pop") do
  q = Queue.new
  Fiber.schedule { LOG << [:pop, q.pop] }
  Fiber.schedule { q << 1 }
end
scen("queue_pop_timeout") { q = Queue.new; Fiber.schedule { LOG << [:pop, q.pop(timeout: 0.01)] } }
scen("sized_push") do
  q = SizedQueue.new(1); q << 0
  Fiber.schedule { q.push(1); LOG << :pushed }
  Fiber.schedule { LOG << [:pop, q.pop] }
end
scen("queue_close") do
  q = Queue.new
  Fiber.schedule { LOG << [:pop, q.pop] }
  Fiber.schedule { q.close }
end
scen("cv") do
  m = Mutex.new; cv = ConditionVariable.new
  Fiber.schedule { m.synchronize { cv.wait(m); LOG << :woken } }
  Fiber.schedule { m.synchronize { cv.signal } }
end
scen("cv_timeout") { m = Mutex.new; cv = ConditionVariable.new; Fiber.schedule { m.synchronize { LOG << [:wait, cv.wait(m, 0.01).class] } } }
scen("mutex_sleep_timeout") { m = Mutex.new; Fiber.schedule { m.synchronize { LOG << [:sleep, m.sleep(0.01).inspect] } } }
scen("thread_join") { t = Thread.new { sleep 0.02 }; Fiber.schedule { t.join; LOG << :joined } }
scen("thread_join_timeout") { t = Thread.new { sleep 0.2 }; Fiber.schedule { LOG << [:join, t.join(0.01).inspect] }; }
scen("thread_value") { t = Thread.new { sleep 0.02; :v }; Fiber.schedule { LOG << [:value, t.value] } }
scen("pipe") do
  r, w = IO.pipe
  Fiber.schedule { LOG << [:read, r.read(3)] }
  Fiber.schedule { w.write("abc"); w.close }
end
scen("pipe_buffer", IOBufferScheduler) do
  r, w = IO.pipe
  Fiber.schedule { LOG << [:read, r.read(3)] }
  Fiber.schedule { w.write("abc"); w.close }
end
scen("pipe_readpartial", IOBufferScheduler) do
  r, w = IO.pipe
  Fiber.schedule { LOG << [:rp, r.readpartial(10)] }
  Fiber.schedule { w.write("xy") }
end
scen("pipe_gets", IOBufferScheduler) do
  r, w = IO.pipe
  Fiber.schedule { LOG << [:gets, r.gets] }
  Fiber.schedule { w.write("l1\n") }
end
scen("wait_readable_timeout") { r, w = IO.pipe; Fiber.schedule { LOG << [:wr, r.wait_readable(0.01).inspect] } }
scen("io_select") { r, w = IO.pipe; Fiber.schedule { LOG << [:sel, IO.select([r], nil, nil, 0.01).inspect] } }
scen("timeout") { Fiber.schedule { begin; Timeout.timeout(0.01) { sleep 1 }; rescue Timeout::Error => e; LOG << e.class; end } }
scen("process_wait") { Fiber.schedule { pid = spawn(RbConfig.ruby, "-e", "exit 3"); _, st = Process.wait2(pid); LOG << st.exitstatus } }
scen("backtick") { Fiber.schedule { LOG << `echo hi`.strip } }
scen("system") { Fiber.schedule { LOG << system("true") } }
scen("getaddrinfo") { Fiber.schedule { LOG << Addrinfo.getaddrinfo("localhost", 80).any? } }
scen("blocking_fiber") { Fiber.schedule { Fiber.blocking { sleep 0.01 }; LOG << Fiber.blocking? } }
scen("io_close_wakes_reader") do
  r, w = IO.pipe
  Fiber.schedule { begin; r.read(1); rescue IOError => e; LOG << e.class; end }
  Fiber.schedule { r.close }
end
scen("file_read", IOBufferScheduler) { Fiber.schedule { LOG << File.read(__FILE__, 5) } }
scen("puts") { Fiber.schedule { $stderr.write(""); LOG << :ok } }

# --- round 2
require "socket"
scen("sleep_rational") { Fiber.schedule { sleep(1/100r) } }
scen("sleep_negative") { Fiber.schedule { sleep(-1) } }
scen("io_wait_events") { r, w = IO.pipe; Fiber.schedule { LOG << [:wait, r.wait(IO::READABLE, 0.01).inspect] } }
scen("io_wait_writable") { r, w = IO.pipe; Fiber.schedule { LOG << [:ww, w.wait_writable(0.01).class] } }
scen("pipe_fill_write", IOBufferScheduler) do
  r, w = IO.pipe
  Fiber.schedule { w.write("x" * 200_000); w.close; LOG << :wrote }
  Fiber.schedule { LOG << [:read, r.read.size] }
end
scen("read_nonblock") { r, w = IO.pipe; Fiber.schedule { LOG << r.read_nonblock(1, exception: false) } }
scen("sysread") do
  r, w = IO.pipe
  Fiber.schedule { LOG << [:sysread, r.sysread(2)] }
  Fiber.schedule { w.syswrite("ab") }
end
scen("file_pread", IOBufferScheduler) { Fiber.schedule { File.open(__FILE__) { |f| LOG << f.pread(4, 2) } } }
scen("file_write", IOBufferScheduler) { Fiber.schedule { File.open(File::NULL, "w") { |f| f.write("x"); LOG << :ok } } }
scen("copy_stream", IOBufferScheduler) do
  r, w = IO.pipe
  Fiber.schedule { IO.copy_stream(File.open(__FILE__), w, 10); w.close }
  Fiber.schedule { LOG << r.read.size }
end
scen("popen") { Fiber.schedule { LOG << IO.popen(["echo", "p"], &:read).strip } }
scen("waitpid_nohang") { Fiber.schedule { pid = spawn("sleep", "0.05"); LOG << Process.waitpid(pid, Process::WNOHANG).inspect; Process.wait(pid); LOG << :reaped } }
scen("wait_any") { Fiber.schedule { spawn("true"); LOG << Process.wait(-1).class } }
scen("detach") { Fiber.schedule { pid = spawn("true"); LOG << Process.detach(pid).value.class } }
scen("tcp", IOBufferScheduler) do
  server = TCPServer.new("127.0.0.1", 0)
  port = server.addr[1]
  Fiber.schedule { c = server.accept; LOG << [:srv, c.gets]; c.write("pong\n"); c.close }
  Fiber.schedule { s = TCPSocket.new("127.0.0.1", port); s.write("ping\n"); LOG << [:cli, s.gets]; s.close }
end
scen("unix_pair", IOBufferScheduler) do
  a, b = UNIXSocket.pair
  Fiber.schedule { LOG << [:recv, a.recv(4)] }
  Fiber.schedule { b.send("abcd", 0) }
end
scen("socket_connect_timeout") do
  Fiber.schedule { begin; Socket.tcp("127.0.0.1", 1, connect_timeout: 0.05); rescue SystemCallError, IO::TimeoutError => e; LOG << e.class; end }
end
scen("io_timeout") { r, w = IO.pipe; r.timeout = 0.01; Fiber.schedule { begin; r.read(1); rescue IO::TimeoutError => e; LOG << e.class; end } }
scen("timeout_read") { r, w = IO.pipe; Fiber.schedule { begin; Timeout.timeout(0.01) { r.read(1) }; rescue Timeout::Error => e; LOG << e.class; end } }
scen("kernel_select") { r, w = IO.pipe; w.write("z"); Fiber.schedule { LOG << select([r], nil, nil, 0.01).flatten.size } }
scen("monitor") do
  require "monitor"
  m = Monitor.new
  Fiber.schedule { m.synchronize { sleep 0.01 } }
  Fiber.schedule { m.synchronize { LOG << :b_in } }
end
scen("thread_queue_cross") do
  q = Queue.new
  Fiber.schedule { LOG << [:pop, q.pop] }
  Thread.new { sleep 0.02; q << :from_thread }
end
scen("mutex_cross_thread") do
  m = Mutex.new
  Thread.new { m.synchronize { sleep 0.03 } }
  sleep 0.005
  Fiber.schedule { m.synchronize { LOG << :got } }
end
scen("nested_schedule") { Fiber.schedule { Fiber.schedule { sleep 0.005; LOG << :inner }; LOG << :outer } }
scen("fiber_raise_blocked") do
  q = Queue.new
  f = Fiber.schedule { begin; q.pop; rescue => e; LOG << e.message; end }
  Fiber.schedule { f.raise("poke") }
end
scen("fiber_kill_blocked") do
  q = Queue.new
  f = Fiber.schedule { begin; q.pop; ensure; LOG << :ensure; end }
  Fiber.schedule { f.kill; LOG << f.alive? }
end

only = ARGV[0]
SCEN.each do |name, (klass, body)|
  next if only && name != only
  LOG.clear
  err = nil
  th = Thread.new do
    Fiber.set_scheduler(klass.new)
    body.call
  rescue Exception => e
    err = e
  end
  unless th.join(5)
    LOG << :HANG; th.kill
  end
  LOG << "#{err.class}: #{err.message}" if err
  puts "#{name}: #{LOG.map(&:to_s).join(' ')}"
end
