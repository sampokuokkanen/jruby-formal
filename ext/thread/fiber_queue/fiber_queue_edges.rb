# Edge cases of Queue/SizedQueue for fibers under the test scheduler. Prints results to diff.
require_relative "../../../core/fiber/scheduler_hooks/scheduler"
def run(label)
  out = nil
  t = Thread.new { Fiber.set_scheduler(Scheduler.new); out = yield }
  out = :hang unless t.join(3)
  t.kill
  puts "#{label}: #{out.inspect}"
end
run("close wakes fiber pop") { q = Queue.new; r = nil; Fiber.schedule { r = q.pop }; Fiber.schedule { q.close }; Fiber.scheduler.run; r }
run("close wakes fiber push") { q = SizedQueue.new(1); q << 1; r = nil; Fiber.schedule { r = (q.push(2) rescue $!.class) }; Fiber.schedule { q.close }; Fiber.scheduler.run; r }
run("pop timeout fiber") { q = Queue.new; r = nil; Fiber.schedule { r = q.pop(timeout: 0.05) }; Fiber.scheduler.run; r }
run("push timeout fiber") { q = SizedQueue.new(1); q << 1; r = nil; Fiber.schedule { r = q.push(2, timeout: 0.05) }; Fiber.scheduler.run; [r, q.size] }
run("num_waiting fibers") { q = Queue.new; 3.times { Fiber.schedule { q.pop } }; n = q.num_waiting; 3.times { q << 1 }; Fiber.scheduler.run; [n, q.num_waiting] }
run("sized num_waiting") { q = SizedQueue.new(1); q << 0; 2.times { |i| Fiber.schedule { q << i } }; n = q.num_waiting; Fiber.schedule { 3.times { q.pop } }; Fiber.scheduler.run; [n, q.num_waiting, q.size] }
run("clear wakes pusher") { q = SizedQueue.new(1); q << 0; r = nil; Fiber.schedule { q << 1; r = :pushed }; Fiber.schedule { q.clear }; Fiber.scheduler.run; [r, q.size] }
run("max= grow wakes") { q = SizedQueue.new(1); q << 0; r = nil; Fiber.schedule { q << 1; r = :pushed }; Fiber.schedule { q.max = 2 }; Fiber.scheduler.run; [r, q.size] }
run("pop timeout 0 fiber") { q = Queue.new; r = :unset; Fiber.schedule { r = q.pop(timeout: 0) }; Fiber.scheduler.run; r }
run("non_block raises") { q = Queue.new; r = nil; Fiber.schedule { r = (q.pop(true) rescue $!.class) }; Fiber.scheduler.run; r }
run("pop from thread while fiber waits") { q = Queue.new; r = nil; Fiber.schedule { r = q.pop }; Thread.new { q << :x }.join; Fiber.scheduler.run; r }
run("fiber raise while pop") { q = Queue.new; r = nil; f = Fiber.schedule { r = (q.pop rescue $!.message) }; Fiber.schedule { f.raise("boom") }; Fiber.scheduler.run; [r, q.num_waiting] }
run("fiber kill while pop") { q = Queue.new; f = Fiber.schedule { q.pop }; Fiber.schedule { f.kill }; Fiber.scheduler.run; [f.alive?, q.num_waiting, (q << 1; q.size)] }
run("cv wait timeout fiber") { m = Mutex.new; cv = ConditionVariable.new; r = nil; Fiber.schedule { m.synchronize { t = Time.now; cv.wait(m, 0.05); r = [m.owned?, (Time.now - t) >= 0.04] } }; Fiber.scheduler.run; r }
run("cv signal fiber from fiber") { m = Mutex.new; cv = ConditionVariable.new; r = []; 2.times { |i| Fiber.schedule { m.synchronize { cv.wait(m); r << i } } }; Fiber.schedule { m.synchronize { cv.signal } }; Fiber.schedule { m.synchronize { cv.signal } }; Fiber.scheduler.run; r.sort }
run("mutex contention fibers") { m = Mutex.new; n = 0; 5.times { Fiber.schedule { 10.times { m.synchronize { x = n; sleep 0.0001; n = x + 1 } } } }; Fiber.scheduler.run; n }
run("mutex sleep fiber") { m = Mutex.new; r = nil; Fiber.schedule { m.synchronize { r = [m.sleep(0.02).class, m.owned?] } }; Fiber.scheduler.run; r }
