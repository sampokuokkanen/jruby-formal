# 5 SIGUSR1 sent quickly; each handler busy-waits 0.2 s. CRuby runs handlers one at a time in the
# main thread (max 1). JRuby runs each on its own JVM signal thread: all 5 at once.
$stdout.sync = true
active = 0; max = 0; m = Mutex.new; runs = 0
trap("USR1") { active += 1; max = [max, active].max; runs += 1; t = Time.now; x = 0; x += 1 while Time.now - t < 0.2; active -= 1 }
main_progress = 0
5.times { Process.kill("USR1", $$); sleep 0.01 }
t = Time.now; main_progress += 1 while Time.now - t < 1.5
p runs: runs, max_concurrent_handlers: max, main_kept_running_during_handlers: main_progress > 0
