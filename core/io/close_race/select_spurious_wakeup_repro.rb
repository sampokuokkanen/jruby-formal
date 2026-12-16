# Thread#run / #wakeup on a thread waiting in IO.select. CRuby (macOS and Linux) keeps waiting until
# the timeout or forever; JRuby returns nil at once, even without a timeout.
r, w = IO.pipe
th = Thread.new { t0 = Time.now; v = IO.select([r], nil, nil, 1.5); [v, (Time.now - t0).round(1)] }
sleep 0.2; th.run; sleep 0.1; (th.wakeup rescue nil)
p timeout_1_5: (th.value rescue $!.class)
r2, w2 = IO.pipe
th2 = Thread.new { IO.select([r2]) }
sleep 0.2; th2.run
p no_timeout_after_run: (th2.join(1) ? th2.value : :still_waiting)
th2.kill
