# Several threads call refine on the same class inside the same module at once, each defining one
# method. Module#refine must return one refinement per class (CRuby: rb_mod_refine under the VM lock),
# so after `using` every method is callable. (module_eval form: the send(:refine) form never activates on JRuby, see send_refine_repro.rb)
Thread.report_on_exception = false
rounds = Integer(ARGV[0] || 200); n = 6
differs = uncallable = 0
rounds.times do
  $t = Class.new
  $h = Module.new
  go = false
  ts = Array.new(n) { |i| Thread.new { Thread.pass until go; $h.module_eval { refine($t) { define_method(:"r#{i}") { i } } } } }
  go = true
  refs = ts.map(&:value)
  differs += 1 if refs.map(&:object_id).uniq.size != 1
  calls = n.times.map { |i| "((o.r#{i} rescue nil) == #{i})" }.join(" && ")
  ok = TOPLEVEL_BINDING.eval("using $h; o = $t.new; #{calls}")
  uncallable += 1 unless ok
end
p rounds: rounds, refinement_differs: differs, refined_method_uncallable: uncallable
