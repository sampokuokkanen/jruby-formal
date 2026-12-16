# Timeouts given per call. Black-hole address 10.255.255.1 for connect timeouts.
require "socket"
require_relative "../../fiber/scheduler_hooks/scheduler"
def m(label)
  t0 = Time.now
  r = begin; yield; rescue Exception => e; e.class; end
  r = r.class unless r.nil? || r.is_a?(Class) || r == false || r.is_a?(Symbol) || r.is_a?(Integer)
  [label, r, (Time.now - t0).round(1)]
end
def cases
  r, w = IO.pipe
  a, b = UNIXSocket.pair
  [
    m("wait_readable(0.3)") { r.wait_readable(0.3) },
    m("wait(IO::READABLE, 0.3)") { r.wait(IO::READABLE, 0.3) },
    m("wait_writable(0.3) on full pipe") { _, w2 = IO.pipe; w2.write_nonblock("x" * 1_000_000) rescue nil; w2.wait_writable(0.3) },
    m("IO.select 0.3") { IO.select([r], nil, nil, 0.3) },
    m("IO.select 0") { IO.select([r], nil, nil, 0) },
    m("unix wait_readable 0.3") { a.wait_readable(0.3) },
    m("TCPSocket connect_timeout") { TCPSocket.new("10.255.255.1", 80, connect_timeout: 0.5) },
    m("Socket.tcp connect_timeout") { Socket.tcp("10.255.255.1", 80, connect_timeout: 0.5) },
    m("Addrinfo#connect timeout") { Addrinfo.tcp("10.255.255.1", 80).connect(timeout: 0.5) },
    m("connect refused") { TCPSocket.new("127.0.0.1", 1) },
    m("Queue#pop timeout") { Queue.new.pop(timeout: 0.3) },
    m("sleep 0.3") { sleep 0.3 },
    m("Thread#join 0.3") { Thread.new { sleep 2 }.join(0.3) },
    m("Timeout.timeout read") { require "timeout"; Timeout.timeout(0.3) { r.read(1) } },
  ]
end
puts "== threads"; cases.each { |c| p c }
puts "== scheduler"
res = nil
t = Thread.new { Fiber.set_scheduler(Scheduler.new); Fiber.schedule { res = cases } }
p(t.join(30) ? :finished : :hung)
res&.each { |c| p c }
