ObjectSpace.define_finalizer(Object.new.tap { |o| $o = o }, proc { puts "fin"; Thread.new { puts "thread from fin" }.join })
at_exit { puts "at_exit" }
