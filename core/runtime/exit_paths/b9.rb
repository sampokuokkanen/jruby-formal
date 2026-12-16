at_exit { Thread.new { exit 12 }.join; puts "after thread exit in at_exit" }
