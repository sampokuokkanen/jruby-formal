# Module#refine called on a module from outside its body (mod.send(:refine, klass) { ... }) must still
# give a refinement that `using mod` activates (CRuby: yes). JRuby: the methods are in the refinement
# (instance_method(:m2).owner) but `using` never activates them, in the same file or another.
S2 = Module.new
S2.send(:refine, String) { def m2 = 2 }
using S2
p same_file: ("x".m2 rescue $!.class)
