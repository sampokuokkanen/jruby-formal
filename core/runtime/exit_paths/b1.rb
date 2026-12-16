Thread.new { Thread.main.raise(SystemExit.new(9)) }; sleep 1; puts "no"
