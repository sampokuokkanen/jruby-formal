# Round 2 sweep: accept/connect variants, Kernel#gets on $stdin, process waits, misc IO.
# Fiber A makes the waiting call, fiber B provides what it waits for. A blocked thread: HANG.
$stdout.sync = true
Warning[:experimental] = false
require_relative "scheduler"
require "socket"
require "tmpdir"

DIR = Dir.mktmpdir
CASES = {}
def c(name, &setup) = CASES[name] = setup  # setup returns [waiter_proc, provider_proc]

c("TCPServer#accept") { s = TCPServer.new("127.0.0.1", 0); [-> { s.accept.class }, -> { TCPSocket.new("127.0.0.1", s.addr[1]) }] }
c("TCPServer#sysaccept") { s = TCPServer.new("127.0.0.1", 0); [-> { s.sysaccept.class }, -> { TCPSocket.new("127.0.0.1", s.addr[1]) }] }
c("UNIXServer#accept") { p = File.join(DIR, "a#{rand(1e9)}"); s = UNIXServer.new(p); [-> { s.accept.class }, -> { UNIXSocket.new(p) }] }
c("Socket#accept") do
  s = Socket.new(:INET, :STREAM); s.bind(Addrinfo.tcp("127.0.0.1", 0)); s.listen(1)
  [-> { s.accept[0].class }, -> { Socket.tcp("127.0.0.1", s.local_address.ip_port) }]
end
c("Socket#sysaccept") do
  s = Socket.new(:INET, :STREAM); s.bind(Addrinfo.tcp("127.0.0.1", 0)); s.listen(1)
  [-> { s.sysaccept[0].class }, -> { Socket.tcp("127.0.0.1", s.local_address.ip_port) }]
end
c("Socket.accept_loop") do
  s = TCPServer.new("127.0.0.1", 0)
  [-> { Socket.accept_loop(s) { |cs, _| break cs.class } }, -> { TCPSocket.new("127.0.0.1", s.addr[1]) }]
end
c("Socket#recv raw") do
  a, b = Socket.pair(:UNIX, :STREAM)
  [-> { a.recv(2) }, -> { b.write("ab") }]
end
c("Socket#read raw") { a, b = Socket.pair(:UNIX, :STREAM); [-> { a.read(2) }, -> { b.write("ab") }] }
c("Socket#recv_nonblock+wait") { a, b = Socket.pair(:UNIX, :STREAM); [-> { a.wait_readable; a.recv_nonblock(2) }, -> { b.write("ab") }] }
c("UDPSocket#recvfrom_nonblock+wait") do
  a = UDPSocket.new; a.bind("127.0.0.1", 0); b = UDPSocket.new
  [-> { a.wait_readable; a.recvfrom_nonblock(2)[0] }, -> { b.send("ab", 0, "127.0.0.1", a.addr[1]) }]
end
c("Kernel#gets $stdin") do
  r, w = IO.pipe; $stdin = r
  [-> { gets }, -> { w.write("line\n") }]
end
c("$stdin.read(2)") { r, w = IO.pipe; $stdin = r; [-> { $stdin.read(2) }, -> { w.write("ab") }] }
c("STDIN reopen gets") do
  r, w = IO.pipe
  io = IO.for_fd(r.fileno, autoclose: false)
  [-> { io.gets }, -> { w.write("x\n") }]
end
c("IO#readlines") { r, w = IO.pipe; [-> { r.readlines.size }, -> { w.write("a\nb\n"); w.close }] }
c("IO#each_byte.first") { r, w = IO.pipe; [-> { r.each_byte.first }, -> { w.write("a") }] }
c("IO#ungetc+read") { r, w = IO.pipe; [-> { r.ungetc("z"); r.read(2) }, -> { w.write("a") }] }
c("IO#read(nil) until EOF") { r, w = IO.pipe; [-> { r.read }, -> { w.write("ab"); w.close }] }
c("IO#wait_priority") { r, w = IO.pipe; [-> { r.wait_priority(0.05).inspect }, -> { w.write("a") }] }
c("IO#wait(timeout)") { r, w = IO.pipe; [-> { r.wait(1).class }, -> { w.write("a") }] }
c("IO.select read") { r, w = IO.pipe; [-> { IO.select([r])[0].size }, -> { w.write("a") }] }
c("IO.select write") { r, w = IO.pipe; (w.write_nonblock("x" * 65536) while true rescue nil); [-> { IO.select(nil, [w])[1].size }, -> { r.read_nonblock(65536) }] }
c("Process.wait spawn") { pid = spawn("sleep", "0.1"); [-> { Process.wait(pid); :ok }, -> { sleep 0.01 }] }
c("Process.waitall") { spawn("sleep", "0.1"); [-> { Process.waitall.size }, -> { sleep 0.01 }] }
c("Process.wait2 -1") { spawn("sleep", "0.1"); [-> { Process.wait2(-1)[1].class }, -> { sleep 0.01 }] }
c("Process::Status.wait") { pid = spawn("sleep", "0.1"); [-> { Process::Status.wait(pid).class }, -> { sleep 0.01 }] }
c("system") { [-> { system("sleep", "0.1") }, -> { sleep 0.01 }] }
c("backtick") { [-> { `sleep 0.1; echo hi`.strip }, -> { sleep 0.01 }] }
c("IO.popen read") { [-> { IO.popen(["sh", "-c", "sleep 0.1; echo p"], &:read).strip }, -> { sleep 0.01 }] }
c("Open3.capture2") { require "open3"; [-> { Open3.capture2("sh", "-c", "sleep 0.1; echo o")[0].strip }, -> { sleep 0.01 }] }
c("Thread#join") { t = Thread.new { sleep 0.1 }; [-> { t.join.class }, -> { sleep 0.01 }] }
c("Thread::Queue#pop from thread") { q = Queue.new; Thread.new { sleep 0.1; q << 1 }; [-> { q.pop }, -> { sleep 0.01 }] }
c("ConditionVariable from thread") do
  m = Mutex.new; cv = ConditionVariable.new; ready = false
  Thread.new { sleep 0.1; m.synchronize { ready = true; cv.signal } }
  [-> { m.synchronize { cv.wait(m) until ready }; :ok }, -> { sleep 0.01 }]
end
c("Kernel#sleep woken by wakeup") { [-> { sleep; :woke }, -> { :noop }] } # no wakeup: should block the fiber only; provider runs
c("Addrinfo#connect") do
  s = TCPServer.new("127.0.0.1", 0)
  [-> { Addrinfo.tcp("127.0.0.1", s.addr[1]).connect.class }, -> { s.accept }]
end
c("Socket.tcp") { s = TCPServer.new("127.0.0.1", 0); [-> { Socket.tcp("127.0.0.1", s.addr[1]).class }, -> { s.accept }] }
c("TCPSocket.new resolv") { s = TCPServer.new("127.0.0.1", 0); [-> { TCPSocket.new("localhost", s.addr[1]).class rescue $!.class }, -> { s.accept rescue nil }] }

only = ARGV[0]
CASES.each do |name, setup|
  next if only && name != only
  out = nil; provided = false
  th = Thread.new do
    Fiber.set_scheduler(Scheduler.new)
    waiter, provider = setup.()
    Fiber.schedule { out = begin; waiter.(); rescue Exception => e; "#{e.class}: #{e.message[0, 60]}"; end }
    Fiber.schedule { provider.(); provided = true }
  rescue Exception => e
    out = "setup #{e.class}: #{e.message[0, 60]}"
  end
  res = if th.join(3)
    out.inspect
  else
    # the sleep case never returns by design; HANG there only matters if the provider did not run
    name.start_with?("Kernel#sleep") ? (provided ? "fiber blocked, provider ran" : "HANG") : (provided ? "HANG (provider ran)" : "HANG")
  end
  th.kill unless th.join(0)
  $stdin = STDIN
  puts "#{name}: #{res}"
end
