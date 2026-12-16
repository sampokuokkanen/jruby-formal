Thread.new { begin; exit 4; ensure; puts "thread ensure" ; end }.join rescue p $!
puts "after"
