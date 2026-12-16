# What a trap handler sees. CRuby: the main thread (its Thread.current[:x], Fiber storage, a Mutex
# it holds is owned?, synchronize raises ThreadError). JRuby: another thread, none of that.
$stdout.sync = true
Thread.current[:who] = :main
Fiber[:fs] = :main_storage
m = Mutex.new
r = {}
trap("USR1") { r[:tl] = Thread.current[:who]; r[:fs] = Fiber[:fs]; r[:owned] = m.owned?; r[:sync] = (begin; m.synchronize { :locked }; rescue => e; e.class; end) }
m.synchronize do
  Process.kill("USR1", $$)
  sleep 0.5
end
sleep 0.5
p r
