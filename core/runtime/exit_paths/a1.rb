at_exit { t = Thread.new { sleep 0.1; puts "thread in at_exit done" }; t.join }
puts "main"
