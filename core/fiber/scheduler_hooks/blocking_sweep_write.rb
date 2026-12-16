# Write-side sweep: the pipe or socket buffer is filled first, so each write must wait for a reader.
# The writing fiber goes first; a second fiber drains. A write that blocks the thread: HANG.
$stdout.sync = true
Warning[:experimental] = false
require_relative "scheduler"
require "socket"

def fill(w)
  loop { w.write_nonblock("x" * 65536) }
rescue IO::WaitWritable
end
def pipe = IO.pipe
def upair = UNIXSocket.pair.reverse
def tpair
  s = TCPServer.new("127.0.0.1", 0); c = TCPSocket.new("127.0.0.1", s.addr[1]); a = s.accept; s.close; [a, c]
end

CASES = {
  "pipe write" => [:pipe, ->(w) { w.write("y" * 100_000) }],
  "pipe syswrite" => [:pipe, ->(w) { w.syswrite("y" * 100_000) }],
  "pipe print" => [:pipe, ->(w) { w.print("y" * 100_000); w.flush; :ok }],
  "pipe <<" => [:pipe, ->(w) { w << ("y" * 100_000); w.flush; :ok }],
  "unix write" => [:upair, ->(w) { w.write("y" * 100_000) }],
  "unix send" => [:upair, ->(w) { w.send("y" * 100_000, 0) }],
  "unix syswrite" => [:upair, ->(w) { w.syswrite("y" * 100_000) }],
  "tcp write" => [:tpair, ->(w) { w.write("y" * 100_000) }],
  "tcp send" => [:tpair, ->(w) { w.send("y" * 100_000, 0) }],
  "tcp syswrite" => [:tpair, ->(w) { w.syswrite("y" * 100_000) }],
}
CASES.each do |name, (kind, op)|
  r, w = send(kind)
  fill(w)
  out = nil
  drain = -> { 50.times { begin; r.read_nonblock(65536); rescue IO::WaitReadable; sleep 0.001; end } }
  th = Thread.new do
    Fiber.set_scheduler(Scheduler.new)
    Fiber.schedule { out = op.(w) }
    Fiber.schedule { drain.() }
  rescue Exception => e
    out = "#{e.class}: #{e.message}"
  end
  res = th.join(3) ? (out.is_a?(String) ? out[0, 90] : out.class.name) : "HANG"
  unless th.join(0)
    Thread.new { loop { r.read_nonblock(65536) rescue sleep(0.001) } }
    th.join(2) || th.kill
  end
  puts "#{name}: #{res}"
  [r, w].each { |io| io.close rescue nil }
end
