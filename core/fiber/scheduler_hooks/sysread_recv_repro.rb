# Inside a fiber scheduler, a read that has to wait must go through the scheduler (io_wait),
# so other fibers keep running. JRuby's IO#sysread and BasicSocket#recv/#recvfrom block the
# thread instead: the writer fiber never runs and the event loop hangs.
Warning[:experimental] = false
require_relative "scheduler"
require "socket"
{
  "IO#sysread" => [-> { IO.pipe }, ->(r) { r.sysread(2) }],
  "UNIXSocket#recv" => [-> { UNIXSocket.pair }, ->(r) { r.recv(2) }],
  "UNIXSocket#recvfrom" => [-> { UNIXSocket.pair }, ->(r) { r.recvfrom(2)[0] }],
}.each do |name, (make, op)|
  r, w = make.()
  got = nil
  t = Thread.new do
    Fiber.set_scheduler(Scheduler.new)
    Fiber.schedule { got = op.(r) }
    Fiber.schedule { w.write("ab") }
  end
  if t.join(2)
    puts "#{name}: #{got.inspect}"
  else
    puts "#{name}: HANG"
    w.write("ab"); t.join(1)
  end
end
