# Reflective reads while other threads change the same structure. Oracle: the read never raises
# (a Java ConcurrentModificationException, NullPointerException or index error is a bug) and
# returns a sane result. Plus: stale method cache after redefinition, concurrent require.
#   ruby readers.rb [SECONDS_PER_SCENARIO]
$stdout.sync = true
Thread.report_on_exception = false
require "tmpdir"
SECS = Float(ARGV[0] || 1.5)
$bad = Hash.new(0); $ex = {}
def bad(k, d) = ($bad[k] += 1; $ex[k] ||= d.to_s[0, 160])

def churn(writers:, reader:)
  stop = false
  ws = Array.new(3) { |i| Thread.new { k = 0; until stop; writers.(i, k += 1); end } }
  rs = Array.new(2) { Thread.new { n = 0; until stop; reader.(); n += 1; end; n } }
  sleep SECS
  stop = true
  (ws + rs).each do |t|
    t.join
  rescue Exception => e
    bad(:"#{$scen}: #{e.class}", "#{e.message} #{e.backtrace&.find { _1.include?('org/jruby') || _1.include?('org.jruby') }}")
  end
end

$scen = "instance_variables vs set/remove"
o = Object.new
churn(writers: ->(i, k) { o.instance_variable_set(:"@w#{i}_#{k % 50}", k); o.remove_instance_variable(:"@w#{i}_#{(k + 25) % 50}") rescue nil },
      reader: -> { o.instance_variables.each { |v| o.instance_variable_get(v) } })

$scen = "ancestors vs include"
c = Class.new
churn(writers: ->(i, k) { c.include(Module.new) if k < 300 },
      reader: -> { a = c.ancestors; bad(:ancestors_nil, a.inspect) if a.include?(nil) })

$scen = "instance_methods vs define/remove"
c = Class.new
churn(writers: ->(i, k) { n = :"m#{i}_#{k % 40}"; c.define_method(n) { 1 }; c.send(:remove_method, :"m#{i}_#{(k + 20) % 40}") rescue nil },
      reader: -> { c.instance_methods(false).each { |m| c.instance_method(m) rescue (bad(:instance_method_vanished, m) unless $!.is_a?(NameError)) } })

$scen = "constants vs const_set/remove"
m = Module.new
churn(writers: ->(i, k) { m.const_set(:"K#{i}_#{k % 40}", k) rescue nil; m.send(:remove_const, :"K#{i}_#{(k + 20) % 40}") rescue nil },
      reader: -> { m.constants.each { |cn| m.const_get(cn) rescue nil } })

$scen = "subclasses vs Class.new"
c = Class.new; keep = []
churn(writers: ->(i, k) { keep << Class.new(c) if k < 500 },
      reader: -> { c.subclasses.each { |s| bad(:subclass_wrong_super, s) unless s.superclass == c } })

$scen = "ObjectSpace.each_object(Class) vs Class.new"
churn(writers: ->(i, k) { Class.new if k < 200 },
      reader: -> { ObjectSpace.each_object(Class).first(50) })

$scen = "singleton_methods vs define_singleton_method"
objs = Array.new(4) { Object.new.tap(&:singleton_class) }
churn(writers: ->(i, k) { objs[i % 4].define_singleton_method(:"s#{k % 30}") { 1 } },
      reader: -> { objs.each { |x| x.singleton_methods; x.methods.size } })

$scen = "class_variables vs set"
c = Class.new
churn(writers: ->(i, k) { c.class_variable_set(:"@@v#{i}_#{k % 40}", k); c.remove_class_variable(:"@@v#{i}_#{(k + 20) % 40}") rescue nil },
      reader: -> { c.class_variables.each { |v| c.class_variable_get(v) rescue nil } })

$scen = "global_variables vs new globals"
churn(writers: ->(i, k) { eval("$gv_#{i}_#{k % 200} = 1") if k < 400 },
      reader: -> { global_variables.size })

$scen = "Symbol.all_symbols vs to_sym"
churn(writers: ->(i, k) { "sy_#{i}_#{k}_#{rand(1e9)}".to_sym if k < 3000 },
      reader: -> { Symbol.all_symbols.size })

$scen = "method cache after redefine"
c = Class.new { def v = 0 }
x = c.new
stale = 0
200.times do |round|
  caller = Thread.new { deadline = Time.now + 1; v = nil; (v = x.v) until v == round + 1 || Time.now > deadline; v }
  c.define_method(:v) { round + 1 }
  stale += 1 unless caller.value == round + 1
  # after define_method returned, a new call must see it at once
  stale += 1 unless x.v == round + 1
end
bad(:stale_method_cache, stale) if stale > 0

$scen = "concurrent require"
dir = Dir.mktmpdir
50.times do |n|
  name = "ReqConst#{n}_#{rand(1e9)}"
  file = File.join(dir, "r#{n}.rb")
  File.write(file, "sleep 0.001\nclass #{name}; def self.ok = true; end\n$req_loads = ($req_loads || 0) + 1\n")
  $req_loads = 0
  ts = Array.new(6) { Thread.new { require file; Object.const_get(name).ok } }
  r = ts.map { |t| t.value rescue $! }
  bad(:require_not_defined_after_return, r.find { _1 != true }.inspect) unless r.all?(true)
  bad(:require_loaded_twice, $req_loads) unless $req_loads == 1
end

puts "seconds #{SECS}"
$bad.sort_by { |k, _| k.to_s }.each { |k, n| puts "  #{k}: #{n}  e.g. #{$ex[k]}" }
puts "  none" if $bad.empty?
