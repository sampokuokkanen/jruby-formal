th = Thread.new { Thread.handle_interrupt(Object => :never) { sleep 0.3; puts "deferred work done" } }; sleep 0.1
