# The main thread blocks in some operation; another thread sends SIGUSR1 to the process. The trap
# handler must run promptly (in the main thread) and, when it raises, interrupt the blocking op.
# Per case: [handler ran?, handler thread == main?, op outcome, seconds].
$stdout.sync = true
class Trapped < StandardError; end
def run(label)
  ran = nil; main = Thread.current
  trap("USR1") { ran = (Thread.current == main); raise Trapped }
  t0 = Time.now
  Thread.new { sleep 0.2; Process.kill("USR1", $$) }
  out = begin; yield; :returned; rescue Trapped; :trapped; rescue Exception => e; e.class; end
  puts "#{label}: #{[!ran.nil?, ran, out, (Time.now - t0).round(1)].inspect}"
  trap("USR1", "DEFAULT")
end
run("sleep") { sleep 3 }
run("Queue#pop") { Queue.new.pop(timeout: 3) }
run("SizedQueue#push") { q = SizedQueue.new(1); q << 1; q.push(2, timeout: 3) }
run("Mutex#lock") { m = Mutex.new; Thread.new { m.lock; sleep 3 }; sleep 0.05; m.lock }
run("Thread#join") { Thread.new { sleep 3 }.join }
run("CV#wait") { m = Mutex.new; cv = ConditionVariable.new; m.synchronize { cv.wait(m, 3) } }
run("IO.select") { r, w = IO.pipe; IO.select([r], nil, nil, 3) }
run("IO#read pipe") { r, w = IO.pipe; Thread.new { sleep 3; w.close }; r.read }
run("Process.wait") { pid = spawn("sleep 3"); begin; Process.wait(pid); ensure; Process.kill(:KILL, pid) rescue nil; end }
run("system") { system("sleep 3") }
run("busy loop") { x = 0; t = Time.now; x += 1 while Time.now - t < 3 }
run("Mutex#synchronize sleep") { m = Mutex.new; m.synchronize { sleep 3 } }
run("handler ensure order") { begin; sleep 3; ensure; $ens = true; end }
puts "ensure ran after trap: #{$ens.inspect}"
