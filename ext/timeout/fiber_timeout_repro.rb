# Timeout.timeout called inside fiber F; F yields while the timer runs and the root fiber
# blocks. CRuby's timeout raises on Thread.current (the thread), so the fiber running at expiry gets it.
require 'timeout'
$stdout.sync = true
log = []
f = Fiber.new do
  Timeout.timeout(0.2) do
    Fiber.yield :suspended_in_timeout
    log << :f_resumed_body
  end
  log << :f_after_timeout
rescue Timeout::Error => e
  log << [:f_rescued, e.class]
end
f.resume
t0 = Process.clock_gettime(Process::CLOCK_MONOTONIC)
begin
  sleep 1
  log << :root_slept_full
rescue Exception => e
  log << [:root_interrupted, e.class]
end
log << [:root_waited, (Process.clock_gettime(Process::CLOCK_MONOTONIC) - t0).round(1)]
log << [:resume_f, (f.resume rescue $!.class)]
p log
