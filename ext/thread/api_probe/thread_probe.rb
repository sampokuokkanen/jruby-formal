# Thread lifecycle and handle_interrupt behaviour, one line per scenario, to diff CRuby against JRuby.
# Scenarios are sequenced with short sleeps; each prints a log of what happened.
$stdout.sync = true
Thread.report_on_exception = false
def probe(name)
  log = []
  r = begin
    yield(log)
  rescue Exception => e
    "#{e.class}: #{e.message}"
  end
  r = r.class.name if r.is_a?(Thread)
  puts "#{name}: #{r.inspect} #{log.inspect}"
end
def settle = sleep(0.1)

probe("never defers raise") do |log|
  t = Thread.new { Thread.handle_interrupt(RuntimeError => :never) { sleep 0.3; log << Thread.pending_interrupt? }; log << :after; sleep 1 }
  settle; t.raise("x"); t.join rescue log << $!.message; log << t.status
end
probe("never then blocking ignored") do |log|
  t = Thread.new { Thread.handle_interrupt(RuntimeError => :never) { sleep 0.3; log << :woke }; log << :unreached }
  settle; t.raise("x"); (t.join rescue log << $!.message)
end
probe("on_blocking fires in sleep") do |log|
  t = Thread.new { Thread.handle_interrupt(RuntimeError => :on_blocking) { x = 0; 200_000.times { x += 1 }; log << :busy_done; sleep 1; log << :unreached } }
  sleep 0.001; t.raise("x"); (t.join rescue log << $!.message)
end
probe("nested immediate inside never") do |log|
  t = Thread.new { Thread.handle_interrupt(RuntimeError => :never) { sleep 0.2; Thread.handle_interrupt(RuntimeError => :immediate) { log << :inner; sleep 1 } } }
  settle; t.raise("x"); (t.join rescue log << $!.message)
end
probe("pending_interrupt? with class") do |log|
  t = Thread.new { Thread.handle_interrupt(Object => :never) { sleep 0.2; log << Thread.pending_interrupt?(RuntimeError) << Thread.pending_interrupt?(IOError) << Thread.current.pending_interrupt? } }
  settle; t.raise("x"); (t.join rescue log << $!.message)
end
probe("kill deferred by never") do |log|
  t = Thread.new { Thread.handle_interrupt(Object => :never) { sleep 0.2; log << :survived_kill }; log << :unreached }
  settle; t.kill; t.join; log << t.status
end
probe("kill in ensure deferred") do |log|
  t = Thread.new { begin; sleep; ensure; log << :ensure_start; sleep 0.2; log << :ensure_end; end }
  settle; t.kill; settle; t.kill; t.join; log << t.status
end
probe("raise in ensure of killed") do |log|
  t = Thread.new { begin; sleep; ensure; log << :ensure_start; sleep 0.3; log << :ensure_end; end }
  settle; t.kill; settle; t.raise("x"); (t.join rescue log << $!.message); log << t.status
end
probe("exit in ensure") do |log|
  t = Thread.new { begin; raise "a"; ensure; Thread.exit; end }
  t.join; log << t.status << t.value.inspect
end
probe("value of killed") do |log|
  t = Thread.new { sleep }; settle; t.kill; log << t.value.inspect << t.status
end
probe("status sequence") do |log|
  t = Thread.new { Thread.stop; x = 0; 10.times { x += 1 } ; sleep 0.2 }
  settle; log << t.status << t.stop?; t.run; sleep 0.05; log << t.status; t.join; log << t.status << t.alive?
end
probe("join raises thread error") do |log|
  t = Thread.new { raise ArgumentError, "bad" }; settle
  log << (t.join rescue $!.class) << (t.value rescue $!.class) << t.status.inspect
end
probe("raise with cause") do |log|
  t = Thread.new { begin; raise "inner"; rescue; sleep; end }
  settle; t.raise(IOError, "outer"); e = (t.join rescue $!); log << e.class << e.cause.inspect
end
probe("raise no args re-raises") do |log|
  t = Thread.new { sleep }; settle; t.raise; e = (t.join rescue $!); log << e.class << e.message
end
probe("raise class with backtrace") do |log|
  t = Thread.new { sleep }; settle; t.raise(IOError, "m", ["a:1"]); e = (t.join rescue $!); log << e.backtrace
end
probe("abort_on_exception") do |log|
  r, w = IO.pipe
  pid = spawn(RbConfig.ruby, "-e", "Thread.report_on_exception=false; t = Thread.new { Thread.current.abort_on_exception = true; raise 'z' }; sleep 1; puts :not_aborted", out: w, err: File::NULL); w.close
  Process.wait(pid); log << r.read.strip << $?.exitstatus
end
probe("report_on_exception output") do |log|
  r, w = IO.pipe
  pid = spawn(RbConfig.ruby, "-e", "t = Thread.new { raise 'rep' }; t.join rescue nil", err: w, out: File::NULL); w.close
  Process.wait(pid); out = r.read; log << out.lines.first.to_s.sub(/0x\h+/, "ADDR").sub(/@-e:\d+/, "@-e").strip
end
probe("main thread kill from other") do |log|
  r, w = IO.pipe
  pid = spawn(RbConfig.ruby, "-e", "at_exit { puts :at_exit }; Thread.new { Thread.main.kill }; sleep 1; puts :unreached", out: w); w.close
  Process.wait(pid); log << r.read.split << $?.exitstatus
end
probe("Thread#raise main from other") do |log|
  r, w = IO.pipe
  pid = spawn(RbConfig.ruby, "-e", "begin; Thread.new { sleep 0.1; Thread.main.raise 'm' }; sleep 2; rescue => e; puts e.message; end", out: w); w.close
  Process.wait(pid); log << r.read.strip
end
probe("join(0) alive") do |log|
  t = Thread.new { sleep 0.2 }; log << t.join(0).inspect; t.join
end
probe("thread group") do |log|
  g = ThreadGroup.new; t = Thread.new { sleep 0.2 }; g.add(t); log << g.list.size << (t.group == g); g.enclose; log << (ThreadGroup::Default.add(t) rescue $!.class); t.join; log << g.list.size
end
probe("Thread.pass ret") { Thread.pass }
probe("Thread#native_thread_id type") { Thread.current.native_thread_id.class }
probe("Thread.handle_interrupt no block") { Thread.handle_interrupt(Object => :never) }
probe("pending_interrupt? bad arg") { Thread.pending_interrupt?(1) }
probe("Thread#fetch") { Thread.current[:fk] = 1; [Thread.current.fetch(:fk), Thread.current.fetch(:nope, 2), (Thread.current.fetch(:nope) rescue $!.class)] }
probe("Thread#key? str") { Thread.current[:ks] = 1; [Thread.current.key?("ks"), Thread.current.keys.include?(:ks)] }
probe("thread_variable? str") { Thread.current.thread_variable_set(:tv, 1); Thread.current.thread_variable?("tv") }
probe("Thread.new in trap-less fork") { Thread.new { Thread.current.inspect =~ /run/ ? :run_in_inspect : Thread.current.inspect.sub(/0x\h+/, "") }.value }
