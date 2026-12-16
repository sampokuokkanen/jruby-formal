# Producers and consumers split between scheduler fibers and plain threads share one Queue/SizedQueue,
# plus a Mutex+ConditionVariable counter. Oracle: every item consumed exactly once, CV waiters all
# wake, no hang (join timeout). Uses CRuby's test/fiber/scheduler.rb (ruby_4_0 copy).
require_relative "../../../core/fiber/scheduler_hooks/scheduler"
Thread.report_on_exception = false
rounds = Integer(ARGV[0] || 100)
res = Hash.new(0)
rounds.times do |r|
  sized = r.odd?
  q = sized ? SizedQueue.new(1 + r % 3) : Queue.new
  per = 20; producers = 3; consumers = 3
  got = Queue.new
  m = Mutex.new; cv = ConditionVariable.new; ready = 0; woke = Queue.new
  fiber_thread = Thread.new do
    Fiber.set_scheduler(Scheduler.new)
    producers.times { |p| Fiber.schedule { per.times { |i| q.push([p, i]) } } }
    consumers.times { Fiber.schedule { loop { x = q.pop; break if x == :stop; got << x } } }
    2.times { Fiber.schedule { m.synchronize { ready += 1; cv.wait(m) until ready < 0 }; woke << :f } }
  end
  threads = producers.times.map { |p| Thread.new { per.times { |i| q.push([p + 10, i]) } } } +
    consumers.times.map { Thread.new { loop { x = q.pop; break if x == :stop; got << x } } } +
    2.times.map { Thread.new { m.synchronize { ready += 1; cv.wait(m) until ready < 0 }; woke << :t } }
  deadline = Time.now + 5
  sleep 0.001 until got.size >= producers * 2 * per || Time.now > deadline
  sleep 0.001 until m.synchronize { ready } >= 4 || Time.now > deadline
  m.synchronize { ready = -1; cv.broadcast }
  (consumers * 2).times { q.push(:stop) }
  ok = fiber_thread.join(5) && threads.all? { |t| t.join(5) }
  items = []; items << got.pop until got.empty?
  expect = (0...producers).flat_map { |p| [p, p + 10].product((0...per).to_a) }.sort
  res[:hang] += 1 unless ok
  res[:items_wrong] += 1 unless items.sort == expect
  res[:cv_missed] += 1 unless woke.size == 4
  [fiber_thread, *threads].each(&:kill) unless ok
end
p rounds: rounds, result: res
