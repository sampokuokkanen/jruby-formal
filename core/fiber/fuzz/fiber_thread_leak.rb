require 'java'
def fiber_threads = java.lang.Thread.getAllStackTraces.keySet.count { |t| t.getName.start_with?("Fiber thread") }
puts "start #{fiber_threads}"
%w[normal kill].each do |how|
  200.times do
    t = Thread.new do
      a = Fiber.new { Fiber.yield }
      a.resume
      b = Fiber.new { a.transfer }   # b ends up suspended in a transfer
      Thread.current.kill if how == "kill"
    end
    t.join
  end
  3.times { java.lang.System.gc; sleep 0.5 }
  puts "#{how}: #{fiber_threads} fiber threads alive after 200 dead owners + GC"
end
