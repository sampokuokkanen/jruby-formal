# Shared runtime structures under parallel threads. Each scenario starts T threads at once on a
# fresh object/class and checks an oracle afterwards. CRuby (GVL) is the control.
#   ruby stress.rb [ROUNDS] [SCENARIO]
$stdout.sync = true
Thread.report_on_exception = false
ROUNDS = Integer(ARGV[0] || 300)
ONLY = ARGV[1]
T = 8
$bad = Hash.new(0); $ex = {}
def bad(k, d) = ($bad[k] += 1; $ex[k] ||= d)

def race(n = T)
  go = false
  ts = Array.new(n) { |i| Thread.new { Thread.pass until go; yield i } }
  go = true
  ts.map { |t| t.value rescue $! }
end

SC = {}
def sc(name, &b) = SC[name] = b

sc("ivars on one object") do
  o = Object.new
  race { |i| 20.times { |k| o.instance_variable_set(:"@v#{i}_#{k}", k) } }
  missing = T * 20 - o.instance_variables.size
  bad(:ivar_lost, "#{missing} missing") if missing != 0
  wrong = T.times.sum { |i| 20.times.count { |k| o.instance_variable_get(:"@v#{i}_#{k}") != k } }
  bad(:ivar_wrong_value, wrong) if wrong != 0
end
sc("ivars on objects of one fresh class") do
  c = Class.new
  objs = Array.new(T) { c.new }
  race { |i| 30.times { |k| objs[i].instance_variable_set(:"@a#{k}", i) } }
  objs.each_with_index { |o, i| bad(:class_ivar_lost, o.instance_variables.size) unless o.instance_variables.size == 30 && o.instance_variable_get(:@a29) == i }
end
sc("singleton_class") do
  o = Object.new
  r = race { o.singleton_class }
  bad(:singleton_differs, r.uniq.size) if r.uniq.size != 1
end
sc("define_singleton_method") do
  o = Object.new
  race { |i| o.define_singleton_method(:"s#{i}") { i } }
  T.times { |i| bad(:singleton_method_lost, i) unless (o.public_send(:"s#{i}") rescue nil) == i }
end
sc("define_method names") do
  c = Class.new
  race { |i| 10.times { |k| c.define_method(:"m#{i}_#{k}") { k } } }
  o = c.new
  T.times { |i| 10.times { |k| bad(:method_lost, "m#{i}_#{k}") unless (o.public_send(:"m#{i}_#{k}") rescue nil) == k } }
end
sc("define and call same name") do
  c = Class.new { def m = 0 }
  o = c.new
  r = race { |i| i.even? ? (c.define_method(:m) { 1 }; :def) : 200.times.map { o.m } }
  r.each { |x| next unless x.is_a?(Array); bad(:call_raised, x) unless x.all? { [0, 1].include?(_1) } }
  bad(:final_not_1, o.m) unless o.m == 1
end
sc("include modules") do
  c = Class.new
  mods = Array.new(T) { |i| Module.new { define_method(:"x#{i}") { i } } }
  race { |i| c.include(mods[i]) }
  missing = mods.reject { |m| c.ancestors.include?(m) }
  bad(:include_lost, missing.size) unless missing.empty?
  o = c.new
  T.times { |i| bad(:include_method_lost, i) unless (o.public_send(:"x#{i}") rescue nil) == i }
end
sc("prepend modules") do
  c = Class.new { def y = :base }
  mods = Array.new(T) { |i| Module.new { define_method(:"p#{i}") { i } } }
  race { |i| c.prepend(mods[i]) }
  missing = mods.reject { |m| c.ancestors.include?(m) }
  bad(:prepend_lost, missing.size) unless missing.empty?
  bad(:prepend_base_lost, 1) unless (c.new.y rescue nil) == :base
end
sc("extend object") do
  o = Object.new
  mods = Array.new(T) { |i| Module.new { define_method(:"e#{i}") { i } } }
  race { |i| o.extend(mods[i]) }
  T.times { |i| bad(:extend_lost, i) unless (o.public_send(:"e#{i}") rescue nil) == i }
end
sc("const_set") do
  m = Module.new
  race { |i| 10.times { |k| m.const_set(:"C#{i}_#{k}", k) } }
  bad(:const_lost, T * 10 - m.constants.size) unless m.constants.size == T * 10
end
sc("subclasses") do
  c = Class.new
  race { 10.times { Class.new(c) } }
  # subclasses are weak; keep references
end
sc("subclasses kept") do
  c = Class.new
  keep = race { Array.new(10) { Class.new(c) } }.flatten
  bad(:subclass_lost, T * 10 - c.subclasses.size) unless c.subclasses.size == T * 10
  keep.size
end
sc("object_id") do
  o = Object.new
  r = race { o.object_id }
  bad(:object_id_differs, r.uniq.size) if r.uniq.size != 1
end
sc("object_id many") do
  objs = Array.new(50) { Object.new }
  r = race { objs.map(&:object_id) }
  bad(:object_id_differs_many, 1) unless r.uniq.size == 1
  bad(:object_id_dup, 1) unless r[0].uniq.size == 50
end
sc("to_sym") do
  s = "sym_#{rand(1 << 40)}"
  r = race { s.dup.to_sym }
  bad(:symbol_differs, r.map(&:object_id).uniq.size) if r.map(&:object_id).uniq.size != 1
end
sc("dedup -@") do
  s = "dd_#{rand(1 << 40)}"
  r = race { -(s.dup) }
  bad(:dedup_differs, r.map(&:object_id).uniq.size) if r.map(&:object_id).uniq.size != 1
end
sc("attr_accessor then use") do
  c = Class.new
  race { |i| c.attr_accessor(:"a#{i}"); o = c.new; o.public_send(:"a#{i}=", i); o.public_send(:"a#{i}") }.each_with_index do |v, i|
    bad(:attr_wrong, v.inspect) unless v == i
  end
end
sc("alias_method while calling") do
  c = Class.new { def orig = :o }
  o = c.new
  race { |i| i.zero? ? 50.times { |k| c.alias_method(:"al#{k}", :orig) } : 300.times.map { o.orig } }.each do |x|
    bad(:alias_call_wrong, x) if x.is_a?(Array) && x.uniq != [:o]
  end
end
sc("class variables") do
  c = Class.new
  race { |i| 10.times { |k| c.class_variable_set(:"@@c#{i}_#{k}", k) } }
  bad(:cvar_lost, T * 10 - c.class_variables.size) unless c.class_variables.size == T * 10
end
sc("method_missing respond_to_missing") do
  c = Class.new { def method_missing(n, *) = n.to_s.start_with?("mm") ? n : super; def respond_to_missing?(n, p = false) = n.to_s.start_with?("mm") || super }
  o = c.new
  race { |i| 100.times.map { |k| o.public_send(:"mm#{k % 5}") } }.each { |x| bad(:mm_wrong, x.class) unless x.is_a?(Array) && x.size == 100 }
end
sc("instance_variable_get cache") do
  c = Class.new { def set(i) = (@a = i; @b = i; [@a, @b]) }
  objs = Array.new(T) { c.new }
  race { |i| 1000.times.all? { objs[i].set(i) == [i, i] } }.each { |x| bad(:ivar_cache_wrong, x) unless x == true }
end
sc("autoload") do
  dir = (@dir ||= Dir.mktmpdir("al")) rescue (require "tmpdir"; @dir = Dir.mktmpdir("al"))
  name = "AlConst#{rand(1 << 30)}"
  path = File.join(@dir, "#{name}.rb")
  File.write(path, "sleep 0.002; #{name} = Object.new\n$al_loads = ($al_loads || 0) + 1\n")
  Object.autoload(name.to_sym, path)
  $al_loads = 0
  r = race { Object.const_get(name) rescue $! }
  bad(:autoload_error, r.find { _1.is_a?(Exception) }.inspect) if r.any? { _1.is_a?(Exception) }
  bad(:autoload_differs, r.map(&:object_id).uniq.size) if r.map(&:object_id).uniq.size != 1
  bad(:autoload_loads, $al_loads) if $al_loads != 1
end

SC.each do |name, b|
  next if ONLY && name != ONLY
  ROUNDS.times do
    b.call
  rescue Exception => e
    bad(:"#{name}: #{e.class}", e.message[0, 100])
  end
end
puts "rounds #{ROUNDS}, threads #{T}"
$bad.sort_by { |k, _| k.to_s }.each { |k, n| puts "  #{k}: #{n}  e.g. #{$ex[k]}" }
puts "  none" if $bad.empty?
