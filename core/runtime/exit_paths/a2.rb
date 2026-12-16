at_exit { Thread.new { sleep 0.2; puts "unjoined at_exit thread ran" } }
puts "main"
