# Fiber A waits on a ConditionVariable; another thread signals it the usual
# way, holding the mutex. A yields still holding m, and the root fiber of the
# same thread locks m. CRuby raises ThreadError (owned by another fiber).
m = Mutex.new
cv = ConditionVariable.new
a = Fiber.new do
  m.synchronize do
    cv.wait(m)
    Fiber.yield
  end
end
other = Thread.new { sleep 0.1; m.synchronize { cv.signal } }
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
