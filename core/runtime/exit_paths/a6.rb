$stdout.sync = true; at_exit { puts "h1"; exit 7 }; at_exit { puts "h2"; raise "boom" }; puts "main"
