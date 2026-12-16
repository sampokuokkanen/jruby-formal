# Fiber A holds m across Mutex#sleep. If another thread locks and unlocks m
# meanwhile (ARGV[0] != "alone"), A comes back owning m without JRuby knowing.
# A then yields still holding m, and the root fiber of the same thread locks m.
# CRuby raises ThreadError (deadlock: owned by another fiber of this thread).
alone = ARGV[0] == "alone"
m = Mutex.new
a = Fiber.new do
  m.synchronize do
    m.sleep(0.3)
    Fiber.yield
  end
end
other = Thread.new { sleep 0.1; m.synchronize { } unless alone }
a.resume
other.join

t = Thread.current
watchdog = Thread.new { sleep 3; t.raise(RuntimeError, "hung: lock never returned") }
r = begin
  m.lock
  :locked
rescue ThreadError => e
  "ThreadError: #{e.message}"
rescue RuntimeError => e
  e.message
ensure
  watchdog.kill
end
p r
