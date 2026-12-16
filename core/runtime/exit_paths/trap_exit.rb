$stdout.sync = true
at_exit { puts "at_exit sees trap_ran=#{$trap_ran.inspect}" }
trap("EXIT") do
  $trap_ran = true
  puts "trap: thread=#{(Thread.new { :t }.value rescue $!.class)} fiber=#{(Fiber.new { :f }.resume rescue $!.class)}"
end
ObjectSpace.define_finalizer(Object.new.tap { |o| $keep = o }, proc { puts "finalizer" })
puts "main"
