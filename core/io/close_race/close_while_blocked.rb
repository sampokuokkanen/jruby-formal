# One thread blocks on an IO operation; another thread closes the IO. CRuby (rb_notify_fd_close):
# the blocked thread gets IOError "stream closed in another thread" promptly, and close returns.
# Prints per case: [blocked op result, close returned in time?, seconds the blocked op took].
require "socket"
Thread.report_on_exception = false
def check(label, io, &op)
  t0 = nil; res = nil
  th = Thread.new { t0 = Time.now; begin; res = op.call(io); rescue Exception => e; res = "#{e.class}: #{e.message[0, 40]}"; end; [res, (Time.now - t0).round(1)] }
  sleep 0.2
  closer = Thread.new { io.close rescue $!.class; :closed }
  c = closer.join(3) ? :close_returned : :close_hung
  r = th.join(3) ? th.value : [:still_blocked, nil]
  puts "#{label}: #{[r[0], c, r[1]].inspect}"
  [th, closer].each(&:kill)
end
r, w = IO.pipe;   check("pipe read", r) { |io| io.read(1) }
r, w = IO.pipe;   check("pipe gets", r) { |io| io.gets }
r, w = IO.pipe;   check("pipe readpartial", r) { |io| io.readpartial(10) }
r, w = IO.pipe;   check("pipe sysread", r) { |io| io.sysread(10) }
r, w = IO.pipe;   check("pipe each_line", r) { |io| io.each_line.first }
r, w = IO.pipe;   check("pipe wait_readable", r) { |io| io.wait_readable }
r, w = IO.pipe;   check("pipe select", r) { |io| IO.select([io]) }
r, w = IO.pipe;   w.write("x" * 65536) rescue nil; r2, w2 = IO.pipe; w2.sync = true
check("pipe write full", w2) { |io| io.write("x" * 1_000_000) }
r, w = IO.pipe;   check("pipe close write end while reader blocked", w) { |io| r.read }
a, b = UNIXSocket.pair; check("unix recv", a) { |io| io.recv(10) }
a, b = UNIXSocket.pair; check("unix read", a) { |io| io.read(10) }
s = TCPServer.new("127.0.0.1", 0); check("tcp accept", s) { |io| io.accept }
s = TCPServer.new("127.0.0.1", 0); c = TCPSocket.new("127.0.0.1", s.addr[1]); sv = s.accept
check("tcp read", c) { |io| io.read(10) }
check("tcp recv", sv) { |io| io.recv(10) }
u = UDPSocket.new; u.bind("127.0.0.1", 0); check("udp recvfrom", u) { |io| io.recvfrom(10) }
r, w = IO.pipe; check("pipe read_nonblock+wait loop", r) { |io| begin; io.read_nonblock(10); rescue IO::WaitReadable; io.wait_readable; retry; end }
