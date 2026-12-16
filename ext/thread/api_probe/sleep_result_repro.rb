# CRuby 3.4: Mutex#sleep(t) returns nil when it times out without a wakeup, else the whole seconds slept;
# ConditionVariable#wait returns that result, so callers can tell a timeout from a signal.
m = Mutex.new
cv = ConditionVariable.new
p sleep_timeout: m.synchronize { m.sleep(0.05) }
p wait_timeout: m.synchronize { cv.wait(m, 0.05) }
p wait_signalled: m.synchronize { Thread.new { sleep 0.05; m.synchronize { cv.signal } }; cv.wait(m, 2) }
# a sub-millisecond timeout still releases the mutex in CRuby
other = nil
m.synchronize do
  t = Thread.new { m.synchronize { other = :got_in } }
  Thread.pass until t.status == "sleep"
  50.times { m.sleep(0.0001) }
  t.join(0.5)
end
p other_thread_got_in_during_tiny_sleeps: other
