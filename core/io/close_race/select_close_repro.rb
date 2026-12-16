# A thread waits in IO.select on an IO that another thread closes. CRuby: Errno::EBADF at once.
# JRuby: no wakeup; blocks forever without a timeout, returns nil when the timeout ends.
require "socket"
Thread.report_on_exception = false
def t(label, timeout)
  r, w = yield
  t0 = Time.now
  th = Thread.new { begin; IO.select([r], nil, nil, timeout); rescue => e; e.class; end }
  sleep 0.2; r.close
  v = th.join(8) ? th.value : :still_blocked_after_8s
  puts "#{label} timeout=#{timeout.inspect}: #{v.inspect} after #{(Time.now - t0).round(1)}s"
  th.kill
end
t("pipe", nil) { IO.pipe }
t("pipe", 5) { IO.pipe }
t("unix", nil) { UNIXSocket.pair }
t("tcp server", nil) { s = TCPServer.new("127.0.0.1", 0); [s, nil] }
