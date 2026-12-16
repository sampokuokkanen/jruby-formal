$stdout.sync = true
require_relative "../../../core/fiber/scheduler_hooks/scheduler"
at_exit { puts "at_exit (scheduler=#{Fiber.scheduler.class})" }
trap("EXIT") { puts "trap" }
Fiber.set_scheduler(Scheduler.new)
Fiber.schedule { sleep 0.1; puts "scheduled fiber finished" }
puts "main end"
