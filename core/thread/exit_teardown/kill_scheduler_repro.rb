# Same hang through a fiber scheduler: the killed thread runs scheduler_close from RubyThread.dispose,
# which waits for a fiber blocked on Queue#pop. JRuby spins in the event loop forever at exit.

require_relative "../../fiber/scheduler_hooks/scheduler"
Thread.report_on_exception = true
t = Thread.new do
  Fiber.set_scheduler(Scheduler.new)
  Fiber.schedule { Queue.new.pop }   # blocks forever on a fiber
  Fiber.scheduler.run                # main fiber of the thread waits in the event loop
end
sleep 0.3
t.kill
p join: t.join(3)&.status.inspect, alive: t.alive?
puts "main done"
