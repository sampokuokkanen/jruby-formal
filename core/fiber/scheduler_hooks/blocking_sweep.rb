# Each read-like call waits on an empty pipe or socket inside a scheduled fiber; a second fiber
# then writes. If the call blocks the thread instead of going through the scheduler, the writer
# never runs: HANG. CRuby 4.0.10 completes all of them.   ruby blocking_sweep.rb
$stdout.sync = true
Warning[:experimental] = false
require_relative "scheduler"
require "socket"

def pipe = IO.pipe
def upair = UNIXSocket.pair
def tpair
  s = TCPServer.new("127.0.0.1", 0); c = TCPSocket.new("127.0.0.1", s.addr[1]); a = s.accept; s.close; [a, c]
end
def udp
  a = UDPSocket.new; a.bind("127.0.0.1", 0); b = UDPSocket.new; b.connect("127.0.0.1", a.addr[1]); [a, b]
end

CASES = {
  "pipe read(n)" => [:pipe, ->(r) { r.read(2) }],
  "pipe readpartial" => [:pipe, ->(r) { r.readpartial(2) }],
  "pipe sysread" => [:pipe, ->(r) { r.sysread(2) }],
  "pipe gets" => [:pipe, ->(r) { r.gets }],
  "pipe getc" => [:pipe, ->(r) { r.getc }],
  "pipe getbyte" => [:pipe, ->(r) { r.getbyte }],
  "pipe readchar" => [:pipe, ->(r) { r.readchar }],
  "pipe each_line.first" => [:pipe, ->(r) { r.each_line.first }],
  "pipe read_nonblock+wait" => [:pipe, ->(r) { r.wait_readable; r.read_nonblock(2) }],
  "pipe pread" => [:pipe, ->(r) { r.pread(2, 0) rescue $!.class }],
  "unix recv" => [:upair, ->(r) { r.recv(2) }],
  "unix recvfrom" => [:upair, ->(r) { r.recvfrom(2)[0] }],
  "unix recvmsg" => [:upair, ->(r) { r.recvmsg(2)[0] }],
  "unix read" => [:upair, ->(r) { r.read(2) }],
  "unix readpartial" => [:upair, ->(r) { r.readpartial(2) }],
  "unix sysread" => [:upair, ->(r) { r.sysread(2) }],
  "unix gets" => [:upair, ->(r) { r.gets }],
  "tcp recv" => [:tpair, ->(r) { r.recv(2) }],
  "tcp recvfrom" => [:tpair, ->(r) { r.recvfrom(2)[0] }],
  "tcp recvmsg" => [:tpair, ->(r) { r.recvmsg(2)[0] }],
  "tcp read" => [:tpair, ->(r) { r.read(2) }],
  "tcp readpartial" => [:tpair, ->(r) { r.readpartial(2) }],
  "tcp sysread" => [:tpair, ->(r) { r.sysread(2) }],
  "tcp gets" => [:tpair, ->(r) { r.gets }],
  "udp recv" => [:udp, ->(r) { r.recv(2) }],
  "udp recvfrom" => [:udp, ->(r) { r.recvfrom(2)[0] }],
  "udp recvmsg" => [:udp, ->(r) { r.recvmsg(2)[0] }],
}

only = ARGV[0]
CASES.each do |name, (kind, op)|
  next if only && name != only
  r, w = send(kind)
  out = nil
  th = Thread.new do
    Fiber.set_scheduler(Scheduler.new)
    Fiber.schedule { out = op.(r) }
    Fiber.schedule { kind == :udp ? w.send("ab\n", 0) : w.write("ab\n") }
  rescue Exception => e
    out = "#{e.class}: #{e.message}"
  end
  res = th.join(3) ? out.inspect : "HANG"
  th.kill unless th.join(0)
  w.write("ab\n") rescue nil # unstick
  th.join(1)
  puts "#{name}: #{res}"
  [r, w].each { |io| io.close rescue nil }
end
