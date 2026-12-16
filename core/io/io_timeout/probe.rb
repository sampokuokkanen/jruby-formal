# IO#timeout= (Ruby 3.2+): blocking ops raise IO::TimeoutError after the timeout. Run plain (threads)
# and under CRuby's test scheduler. Per case: [result or exception class, seconds rounded].
require "socket"
require_relative "../../fiber/scheduler_hooks/scheduler"
$stdout.sync = true
def m(label)
  t0 = Time.now
  r = begin; yield; rescue Exception => e; e.class; end
  v = [label, r.is_a?(String) && r.size > 20 ? :data : r, (Time.now - t0).round(1)]
  $stderr.puts v.inspect if ENV["TRACE"]
  v
end
def cases
  out = []
  r, w = IO.pipe; r.timeout = 0.3
  out << m("pipe read") { r.read(1) }
  out << m("pipe gets") { r.gets }
  out << m("pipe readpartial") { r.readpartial(1) }
  out << m("pipe sysread") { r.sysread(1) }
  out << m("pipe wait_readable (ignores timeout)") { r.wait_readable(0.1) }
  r2, w2 = IO.pipe; w2.timeout = 0.3
  out << m("pipe write full") { w2.write("x" * 1_000_000) }
  out << m("pipe syswrite full") { w2.syswrite("x" * 1_000_000) }
  a, b = UNIXSocket.pair; a.timeout = 0.3
  out << m("unix recv") { a.recv(1) }
  out << m("unix read") { a.read(1) }
  s = TCPServer.new("127.0.0.1", 0); s.timeout = 0.3
  out << m("tcp accept") { s.accept }
  c = TCPSocket.new("127.0.0.1", s.addr[1]); c.timeout = 0.3
  out << m("tcp read") { c.read(1) }
  out << m("tcp recv") { c.recv(1) }
  u = UDPSocket.new; u.bind("127.0.0.1", 0); u.timeout = 0.3
  out << m("udp recvfrom") { u.recvfrom(1) }
  r3, w3 = IO.pipe; r3.timeout = 0.3; w3.write("ab")
  out << m("data available") { r3.read(2) }
  out << m("timeout getter") { r3.timeout }
  out << m("timeout nil clears") { r3.timeout = nil; r3.timeout }
  out << m("timeout negative") { r3.timeout = -1 }
  out << m("timeout string") { r3.timeout = "1" }
  out << m("File timeout") { File.open(__FILE__) { |f| f.timeout = 0.1; f.read(5) } }
  out << m("TimeoutError ancestors") { IO::TimeoutError.ancestors.take(3) }
  out
end
puts "== threads"
cases.each { |c| p c }
puts "== scheduler"
res = nil
t = Thread.new { Fiber.set_scheduler(Scheduler.new); Fiber.schedule { res = cases } }
p(t.join(20) ? :finished : :hung)
res&.each { |c| p c }
