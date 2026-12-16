Thread.new { at_exit { puts "registered from thread" } }.join; puts "main"
