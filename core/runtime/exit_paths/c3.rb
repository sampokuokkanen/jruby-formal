Signal.trap("TERM") { puts "term"; exit 13 }; Process.kill("TERM", $$); sleep 1
