# Thread exception behavior, printed one line per case for diffing. stderr is reduced to :reported (the report text itself differs between Rubies).
$stdout.sync = true
require "stringio"
def cap
  old = $stderr; $stderr = StringIO.new
  r = begin; yield; rescue Exception => e; "raised #{e.class}: #{e.message}"; end
  err = $stderr.string
  [r, err.include?("terminated with exception") ? :reported : (err.empty? ? nil : err.lines.first.strip[0, 60])]
ensure
  $stderr = old
end
def c(label, &b) = puts("#{label}: #{cap(&b).inspect}")
c("report default") { t = Thread.new { raise "r1" }; t.join rescue $!.message }
c("report false") { t = Thread.new { Thread.current.report_on_exception = false; raise "r2" }; t.join rescue $!.message }
c("report when killed") { t = Thread.new { sleep }; sleep 0.05; t.kill; t.join; t.status }
c("report SystemExit") { t = Thread.new { exit 1 }; begin; t.join; rescue SystemExit => e; [:sysexit, e.status]; end }
c("report on raise from outside") { t = Thread.new { sleep }; sleep 0.05; t.raise("ext"); (t.join rescue $!.message) }
c("value reraises same object") { e = RuntimeError.new("v"); t = Thread.new { Thread.current.report_on_exception = false; raise e }; (t.value rescue $!).equal?(e) }
c("join twice reraises") { t = Thread.new { Thread.current.report_on_exception = false; raise "j" }; a = (t.join rescue $!.message); b = (t.join rescue $!.message); [a, b] }
c("join timeout on dead raised") { t = Thread.new { Thread.current.report_on_exception = false; raise "jt" }; sleep 0.05; (t.join(0) rescue $!.message) }
c("status after raise") { t = Thread.new { Thread.current.report_on_exception = false; raise "s" }; sleep 0.05; [t.status, t.alive?] }
c("status after kill") { t = Thread.new { sleep }; sleep 0.05; t.kill; t.join; [t.status, t.alive?] }
c("value of killed") { t = Thread.new { sleep }; sleep 0.05; t.kill; t.value }
c("abort_on_exception thread") { r = nil; th = Thread.new { Thread.current.report_on_exception = false; Thread.current.abort_on_exception = true; Thread.stop; raise "abort" }; sleep 0.05; begin; th.run; sleep 0.2; r = :not_aborted; rescue => e; r = e.message; end; r }
c("raise with cause in thread") { t = Thread.new { Thread.current.report_on_exception = false; begin; raise "inner"; rescue; raise "outer"; end }; e = (t.join rescue $!); [e.message, e.cause&.message] }
c("raise class with message") { t = Thread.new { sleep }; sleep 0.05; t.raise(ArgumentError, "am"); e = (t.join rescue $!); [e.class, e.message] }
c("raise no args") { t = Thread.new { sleep }; sleep 0.05; t.raise; e = (t.join rescue $!); [e.class, e.message] }
c("raise with cause kw") { t = Thread.new { sleep }; sleep 0.05; t.raise("c", cause: IOError.new("io")); e = (t.join rescue $!); [e.message, e.cause.class] }
c("raise dead thread") { t = Thread.new {}; t.join; t.raise("x") }
c("raise backtrace from target") { t = Thread.new { Thread.current.report_on_exception = false; sleep }; sleep 0.05; t.raise("bt"); e = (t.join rescue $!); e.backtrace.nil? ? :nil : e.backtrace.size > 0 }
c("handle_interrupt never then pending") { r = []; t = Thread.new { Thread.handle_interrupt(RuntimeError => :never) { sleep 0.1; r << Thread.pending_interrupt?; r << Thread.pending_interrupt?(RuntimeError) }; sleep 1 }; sleep 0.03; t.raise("hi"); (t.join rescue r << $!.message); r }
c("handle_interrupt on_blocking") { r = []; t = Thread.new { Thread.handle_interrupt(RuntimeError => :on_blocking) { x = 0; 200_000.times { x += 1 }; r << :cpu_done; sleep 1; r << :after_sleep } }; sleep 0.01; t.raise("ob"); (t.join rescue r << $!.message); r }
c("handle_interrupt kill never") { r = []; t = Thread.new { Thread.handle_interrupt(Object => :never) { sleep 0.1; r << :survived }; r << :after }; sleep 0.03; t.kill; t.join; r }
c("handle_interrupt bad arg") { Thread.handle_interrupt(RuntimeError => :sometimes) {} }
c("handle_interrupt no block") { Thread.handle_interrupt(RuntimeError => :never) }
c("pending_interrupt? bad arg") { Thread.pending_interrupt?(1) }
c("report_on_exception global") { Thread.report_on_exception = false; t = Thread.new { raise "g" }; (t.join rescue nil); Thread.report_on_exception = true; :ok }
c("ensure runs on raise") { r = []; t = Thread.new { begin; sleep; ensure; r << :ens; end }; sleep 0.05; t.raise("e"); (t.join rescue nil); r }
c("exception in ensure on kill") { t = Thread.new { begin; sleep; ensure; raise "in ensure"; end }; sleep 0.05; t.kill; (t.join rescue $!.message) }
c("thread name in report") { t = Thread.new { Thread.current.name = "worker"; raise "named" }; (t.join rescue nil); :ok }
c("Thread#fetch missing") { Thread.current.fetch(:nope) }
c("Thread#fetch default block") { Thread.current.fetch(:nope) { |k| [:blk, k] } }
c("Thread#[]= frozen") { Thread.current.freeze rescue $!.class }
c("thread_variable? str") { Thread.current.thread_variable_set("tv", 1); [Thread.current.thread_variable?(:tv), Thread.current.thread_variables.include?(:tv)] }
c("Thread.new no block") { Thread.new }
c("Thread.start subclass init") { k = Class.new(Thread) { def initialize; super { :x }; end }; k.start { :y }.value rescue $!.class }
c("Thread subclass no super") { k = Class.new(Thread) { def initialize(*) = nil }; k.new { }.join }
