# Monitor is owned by a fiber in CRuby (rb_fiber_current / fiber serial), not by a thread.
# Fiber A enters the monitor and yields; the root fiber of the same thread then asks.
require 'monitor'
$stdout.sync = true
m = Monitor.new
a = Fiber.new { m.enter; Fiber.yield; m.exit; :a_done }
a.resume
p owned_by_root: m.mon_owned?
p root_try_enter: m.try_enter
begin
  m.exit
  p root_exit: :ok
rescue => e
  p root_exit: e.class
end
p a: (a.resume rescue $!)
