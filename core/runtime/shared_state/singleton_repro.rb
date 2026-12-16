# Threads that first touch the singleton class of the same object at the same time must all get
# the same one (CRuby: rb_singleton_class under the VM lock). Counts rounds where they did not,
# and rounds where a singleton method or an extended module was lost.
Thread.report_on_exception = false
rounds = Integer(ARGV[0] || 500)
t = 4
differs = lost_method = lost_extend = 0
def race(n)
  go = false
  ts = Array.new(n) { |i| Thread.new { Thread.pass until go; yield i } }
  go = true
  ts.map(&:value)
end
rounds.times do
  o = Object.new
  differs += 1 if race(t) { o.singleton_class }.uniq.size != 1
  o = Object.new
  race(t) { |i| o.define_singleton_method(:"m#{i}") { i } }
  lost_method += 1 unless t.times.all? { |i| o.respond_to?(:"m#{i}") }
  o = Object.new
  mods = Array.new(t) { Module.new }
  race(t) { |i| o.extend(mods[i]) }
  lost_extend += 1 unless mods.all? { |m| o.is_a?(m) }
end
p rounds: rounds, singleton_class_differs: differs, singleton_method_lost: lost_method, extend_lost: lost_extend
