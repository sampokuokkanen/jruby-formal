th = Thread.new { begin; sleep; ensure; puts "thread ensure at exit"; end }; sleep 0.1
