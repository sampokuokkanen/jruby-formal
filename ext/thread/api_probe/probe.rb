# Return values and errors of thread sync APIs, one line each, to diff CRuby against JRuby.
$stdout.sync = true
def probe(name)
  r = begin
    v = yield
    v.is_a?(Thread) || v.is_a?(Thread::Mutex) || v.is_a?(Thread::ConditionVariable) || v.is_a?(Thread::Queue) ? v.class.name.split('::').last.downcase + "(self?)" : v.inspect
  rescue Exception => e
    "#{e.class}: #{e.message}"
  end
  puts "#{name}: #{r}"
end
m = Mutex.new
cv = ConditionVariable.new
probe("cv.wait timeout") { m.synchronize { cv.wait(m, 0.01) } }
probe("cv.wait signalled") { m.synchronize { Thread.new { sleep 0.05; m.synchronize { cv.signal } }; cv.wait(m, 2) } }
probe("m.sleep timeout") { m.synchronize { m.sleep(0.01) } }
probe("m.sleep woken") { m.synchronize { t = Thread.current; Thread.new { sleep 0.05; t.wakeup }; m.sleep(2) } }
probe("m.sleep unlocked") { m.sleep(0.01) }
probe("m.sleep negative") { m.synchronize { m.sleep(-1) } }
probe("m.sleep nil") { m.synchronize { t = Thread.current; Thread.new { sleep 0.05; t.wakeup }; m.sleep(nil) } }
probe("m.sleep string") { m.synchronize { m.sleep("1") } }
probe("m.unlock unlocked") { m.unlock }
probe("m.unlock other thread") { m.lock; Thread.new { m.unlock rescue $! }.value.then { |e| m.unlock; e.inspect } }
probe("m.lock twice") { m.lock; begin; m.lock; ensure; m.unlock; end }
probe("m.try_lock owned") { m.lock; begin; m.try_lock; ensure; m.unlock; end }
probe("m.synchronize no block") { m.synchronize }
probe("cv.wait unlocked") { cv.wait(m, 0.01) }
probe("cv.signal ret") { cv.signal }
probe("cv.broadcast ret") { cv.broadcast }
q = Queue.new
probe("q.pop timeout:-1") { q.pop(timeout: -1) }
probe("q.pop timeout:'x'") { q.pop(timeout: "x") }
probe("q.pop true+timeout") { q.pop(true, timeout: 1) }
probe("q.pop closed empty") { q2 = Queue.new; q2.close; q2.pop }
probe("q.pop(true) closed empty") { q2 = Queue.new; q2.close; q2.pop(true) }
probe("q.push closed") { q2 = Queue.new; q2.close; q2.push(1) }
probe("q.close ret") { Queue.new.close.class }
probe("q.close twice") { q2 = Queue.new; q2.close; q2.close.class }
probe("q.num_waiting") { q.num_waiting }
probe("q.freeze") { Queue.new.freeze }
probe("q.marshal") { Marshal.dump(Queue.new) }
probe("Queue.new(nil)") { Queue.new(nil) }
probe("Queue.new([1,2]).size") { Queue.new([1, 2]).size }
probe("Queue.new(1..3).size") { Queue.new(1..3).size }
probe("q.empty? after close") { q2 = Queue.new([1]); q2.close; [q2.empty?, q2.size, q2.pop, q2.pop] }
sq = SizedQueue.new(1)
probe("SizedQueue.new(0)") { SizedQueue.new(0) }
probe("SizedQueue.new(-1)") { SizedQueue.new(-1) }
probe("SizedQueue.new(1.5).max") { SizedQueue.new(1.5).max }
probe("sq.max = 0") { sq.max = 0 }
probe("sq.push timeout full") { sq << 1; sq.push(2, timeout: 0.01) }
probe("sq.push true full") { sq.push(2, true) }
probe("sq.push closed full") { s = SizedQueue.new(1); s << 1; s.close; s.push(2) }
probe("sq.push closed full true") { s = SizedQueue.new(1); s << 1; s.close; s.push(2, true) }
probe("sq.push closed full timeout") { s = SizedQueue.new(1); s << 1; s.close; s.push(2, timeout: 0.01) }
probe("sq.push true+timeout") { sq.push(2, true, timeout: 1) }
probe("sq.num_waiting") { sq.num_waiting }
probe("sq.clear ret") { sq.clear.class }
probe("sq.close then pop") { s = SizedQueue.new(2); s << 1; s.close; [s.pop, s.pop] }
probe("Thread.new no block") { Thread.new }
probe("t.join timeout") { Thread.new { sleep 1 }.join(0.01) }
probe("t.join negative") { Thread.new { sleep 0.05 }.join(-1) }
probe("t.join nil") { Thread.new { :x }.join(nil).class }
probe("t.value killed") { t = Thread.new { sleep }; sleep 0.01; t.kill; t.value }
probe("t.status killed") { t = Thread.new { sleep }; sleep 0.01; t.kill; t.join; t.status }
probe("t.status raised") { t = Thread.new { raise "x" }; t.report_on_exception = false; (t.join rescue nil); t.status }
probe("t.wakeup dead") { t = Thread.new {}; t.join; t.wakeup }
probe("t.raise dead") { t = Thread.new {}; t.join; t.raise("x") }
probe("t.kill dead ret") { t = Thread.new {}; t.join; t.kill.class }
probe("t.pending_interrupt?") { Thread.current.pending_interrupt? }
probe("handle_interrupt bad") { Thread.handle_interrupt(1 => :never) {} }
probe("handle_interrupt bad timing") { Thread.handle_interrupt(Exception => :sometimes) {} }
probe("t[] string key") { Thread.current["k"] = 1; Thread.current[:k] }
probe("t[] int key") { Thread.current[1] }
probe("thread_variable_get str") { Thread.current.thread_variable_set("v", 2); Thread.current.thread_variable_get(:v) }
probe("t.name=non-string") { Thread.new { sleep 0.01 }.tap { |t| t.name = 5 }.name }
probe("t.priority=100") { t = Thread.new { sleep 0.01 }; t.priority = 100; t.priority }
probe("Fiber[] non-symbol") { Fiber["k"] }
probe("Fiber[]= non-symbol") { Fiber["k"] = 1 }
probe("Fiber.new storage bad") { Fiber.new(storage: 1) {} }
probe("Fiber.new storage str key") { Fiber.new(storage: {"a" => 1}) {} }
probe("Fiber storage=") { Fiber.current.storage = {a: 1}; Fiber[:a] }
probe("Fiber storage= other") { f = Fiber.new { Fiber.yield }; f.resume; f.storage = {} }
probe("Fiber storage other") { f = Fiber.new { Fiber.yield }; f.resume; f.storage }
