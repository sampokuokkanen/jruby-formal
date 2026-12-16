$stdout.sync = true; trap("EXIT") { puts "trap exit" }; at_exit { puts "at_exit" }; puts "main"
