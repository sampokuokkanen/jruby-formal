# Callers spin on a call site in hot loops (JIT-compiled) while the main thread changes what the
# call resolves to. Oracle: after the change is done (plus a short grace), every caller sees the
# new result; a caller never sees a value older than the last one it saw (no flip-flop).
Thread.report_on_exception = false; $VERBOSE = nil
CASES = {
  "redefine method"        => ->(k, v) { k.class_eval { define_method(:m) { v } } },
  "include module"         => ->(k, v) { k.include(Module.new { define_method(:m) { v } }) },
  "prepend module"         => ->(k, v) { k.prepend(Module.new { define_method(:m) { v } }) },
  "superclass redefine"    => ->(k, v) { k.superclass.class_eval { define_method(:m) { v } }; k.class_eval { remove_method(:m) rescue nil } },
  "singleton redefine"     => ->(k, v) { $obj.define_singleton_method(:m) { v } },
  "refine via using"       => nil,
  "alias_method"           => ->(k, v) { k.class_eval { define_method(:"m#{v}") { v }; alias_method :m, :"m#{v}" } },
  "method_missing"         => ->(k, v) { k.class_eval { remove_method(:m) rescue nil; define_method(:method_missing) { |*| v } } },
  "constant"               => :const,
}
res = Hash.new { |h, k| h[k] = Hash.new(0) }
CASES.each do |name, change|
  next if change.nil?
  Integer(ENV.fetch("ROUNDS", "20")).times do
    base = Class.new { def m = 0 }
    k = Class.new(base) { def m = 0 }
    $obj = k.new
    holder = Module.new; holder.const_set(:C, 0)
    stop = false; last = Array.new(4, 0); backwards = 0
    callers = 4.times.map { |i| Thread.new {
      o = name == "singleton redefine" ? $obj : k.new
      until stop
        v = change == :const ? holder::C : o.m
        backwards += 1 if v < last[i]
        last[i] = v
      end } }
    sleep 0.05
    1.upto(10) { |v| change == :const ? holder.const_set(:C, v) : change.(k, v); sleep 0.005 }
    sleep 0.05
    stale = last.count { _1 != 10 }
    stop = true; callers.each(&:join)
    res[name][:stale] += stale; res[name][:backwards] += backwards
  end
end
res.each { |n, r| puts "#{n}: #{r.to_h}" }
