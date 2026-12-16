# Default visibility of `def` in blocks run as class bodies, written directly at the top level.
def pub?(mod, m) = mod.public_method_defined?(m) ? :public : (mod.private_method_defined?(m) ? :private : :missing)
C1 = Class.new { def a = 1 }
M1 = Module.new { def a = 1 }
class Foo; end
Foo.class_eval { def b = 1 }
Foo.module_eval { def c = 1 }
Foo.class_exec { def d = 1 }
St = Struct.new(:x) { def e = 1 }
Da = Data.define(:x) { def f = 1 }
R = Module.new; ref = R.send(:refine, String) { def g = 1 }
o = Object.new; o.singleton_class.class_eval { def h = 1 }
o2 = Object.new; o2.instance_eval { def i = 1 }
p C1: pub?(C1, :a), M1: pub?(M1, :a), class_eval: pub?(Foo, :b), module_eval: pub?(Foo, :c), class_exec: pub?(Foo, :d),
  Struct: pub?(St, :e), Data: pub?(Da, :f), refine_send: pub?(ref, :g), singleton_class_eval: pub?(o.singleton_class, :h), instance_eval: pub?(o2.singleton_class, :i)
private
C2 = Class.new { def a = 1 }
Foo.class_eval { def j = 1 }
p after_private_C2: pub?(C2, :a), after_private_class_eval: pub?(Foo, :j)
