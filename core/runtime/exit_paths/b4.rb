$stdout.sync = true; at_exit { puts "in at_exit #{$!.inspect}" }; raise "top"
