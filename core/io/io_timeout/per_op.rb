# One IO operation per process with IO#timeout = 0.3 (pass the op name). Run with a hard limit:
#   for op in read gets readpartial sysread write syswrite unix_recv unix_read accept getc each_byte readline; do timeout -s KILL 5 ruby per_op.rb $op; done
require "socket"
op = ARGV[0]
r, w = IO.pipe; r.timeout = 0.3
r2, w2 = IO.pipe; w2.timeout = 0.3
a, b = UNIXSocket.pair; a.timeout = 0.3
s = TCPServer.new("127.0.0.1", 0); s.timeout = 0.3
t0 = Time.now
res = begin
  case op
  when "read" then r.read(1)
  when "gets" then r.gets
  when "readpartial" then r.readpartial(1)
  when "sysread" then r.sysread(1)
  when "read_nonblock_wait" then (r.read_nonblock(1) rescue IO::WaitReadable; r.wait_readable)
  when "write" then w2.write("x" * 1_000_000)
  when "syswrite" then w2.syswrite("x" * 1_000_000)
  when "unix_recv" then a.recv(1)
  when "unix_read" then a.read(1)
  when "accept" then s.accept
  when "getc" then r.getc
  when "each_byte" then r.each_byte.first
  when "readline" then r.readline
  end
rescue Exception => e
  e.class
end
puts "#{op}: #{res.inspect} #{(Time.now - t0).round(1)}s"
