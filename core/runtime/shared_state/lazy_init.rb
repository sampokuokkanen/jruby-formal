# Lazily created per-object structures, first touched by several threads at once.
#   ruby lazy_init.rb [ROUNDS]
$stdout.sync = true
Thread.report_on_exception = false
ROUNDS = Integer(ARGV[0] || 300)
T = 6
$bad = Hash.new(0); $ex = {}
def bad(k, d) = ($bad[k] += 1; $ex[k] ||= d.to_s[0, 120])
def race(n = T)
  go = false
  ts = Array.new(n) { |i| Thread.new { Thread.pass until go; yield i } }
  go = true
  ts.map { |t| t.value rescue $! }
end

ROUNDS.times do
  target = Thread.new { sleep }
  Thread.pass until target.status == "sleep"
  race { |i| target[:"k#{i}"] = i }
  bad(:thread_local_lost, target.keys.size) unless T.times.all? { |i| target[:"k#{i}"] == i }
  race { |i| target.thread_variable_set(:"v#{i}", i) }
  bad(:thread_variable_lost, target.thread_variables.size) unless T.times.all? { |i| target.thread_variable_get(:"v#{i}") == i }
  target.kill; target.join

  wm = ObjectSpace::WeakMap.new
  keys = Array.new(T) { Object.new }
  race { |i| wm[keys[i]] = i }
  bad(:weakmap_lost, wm.size) unless T.times.all? { |i| wm[keys[i]] == i }

  wk = ObjectSpace::WeakKeyMap.new
  race { |i| wk[keys[i]] = i }
  bad(:weakkeymap_lost, 1) unless T.times.all? { |i| wk[keys[i]] == i }

  c = Class.new
  race { |i| c.instance_variable_set(:"@ci#{i}", i) }
  bad(:class_ivar_lost, c.instance_variables.size) unless c.instance_variables.size == T

  m = Module.new
  race { |i| m.define_singleton_method(:"ms#{i}") { i } }
  bad(:module_singleton_lost, 1) unless T.times.all? { |i| (m.public_send(:"ms#{i}") rescue nil) == i }

  m2 = Module.new
  race { |i| m2.autoload(:"Auto#{i}", "/nonexistent/auto#{i}.rb") }
  bad(:autoload_registration_lost, 1) unless T.times.all? { |i| m2.autoload?(:"Auto#{i}") }

  s = Struct.new(:a, :b).new(1, 2)
  r = race { s.a + s.b }
  bad(:struct_wrong, r.uniq) unless r.uniq == [3]

  d = Data.define(:x).new(x: 5)
  r = race { d.x }
  bad(:data_wrong, r.uniq) unless r.uniq == [5]

  str = +"abc"
  race { |i| str.instance_variable_set(:"@s#{i}", i) }
  bad(:string_ivar_lost, str.instance_variables.size) unless str.instance_variables.size == T

  arr = []
  race { |i| arr.instance_variable_set(:"@a#{i}", i) }
  bad(:array_ivar_lost, arr.instance_variables.size) unless arr.instance_variables.size == T

  ex = RuntimeError.new("x")
  race { |i| ex.instance_variable_set(:"@e#{i}", i) }
  bad(:exception_ivar_lost, ex.instance_variables.size) unless ex.instance_variables.size == T

  pr = proc {}
  race { |i| pr.instance_variable_set(:"@p#{i}", i) }
  bad(:proc_ivar_lost, pr.instance_variables.size) unless pr.instance_variables.size == T
end
puts "rounds #{ROUNDS}"
$bad.sort_by { |k, _| k.to_s }.each { |k, n| puts "  #{k}: #{n}  e.g. #{$ex[k]}" }
puts "  none" if $bad.empty?
