def v(mod, m) = mod.public_method_defined?(m) ? :pub : mod.protected_method_defined?(m) ? :prot : mod.private_method_defined?(m) ? :priv : :none
$r = r = {}
class A
  private
  define_method(:dm) { 1 }
  attr_accessor :aa
  alias_method :al, :dm
  def self.sm = 1
  protected
  define_method(:dmp) { 1 }
  public
  private def pd = 1
  def after_pd = 1
  module_eval { def me = 1 }
  [1].each { def inblk = 1 }
  private
  class_eval "def ce_str = 1"
  instance_eval { def ie = 1 }
  def m2 = 1
  public
  def self.cls2 = 1
end
r.merge!(dm: v(A,:dm), aa: v(A,:aa), aa_set: v(A,:aa=), al: v(A,:al), dmp: v(A,:dmp), pd: v(A,:pd), after_pd: v(A,:after_pd), me: v(A,:me), inblk: v(A,:inblk), ce_str: v(A,:ce_str), m2: v(A,:m2))
module M
  module_function
  def mf = 1
  define_method(:mfdm) { 1 }
  attr_reader :mfar
  public
  def pub_after = 1
end
r.merge!(mf_inst: v(M,:mf), mf_single: M.respond_to?(:mf), mfdm_inst: v(M,:mfdm), mfdm_single: M.respond_to?(:mfdm), mfar: v(M,:mfar), pub_after: v(M,:pub_after))
class B
  private
  Struct.new(:x) { def sx = 1 }.then { |s| $r[:struct_in_private] = v(s, :sx) }
  Class.new { def cx = 1 }.then { |c| $r[:classnew_in_private] = v(c, :cx) }
  define_singleton_method(:dsm) { 1 }
  $r[:dsm] = B.singleton_class.public_method_defined?(:dsm)
end
class C
  private
  def initialize_copy(o) = super
  def respond_to_missing?(*) = super
  public
  def initialize = nil
  def initialize_clone(*) = super
end
r.merge!(init: v(C,:initialize), init_clone: v(C,:initialize_clone), rtm: v(C,:respond_to_missing?))
class D; def method_missing(*) = 1; private; end
r[:mm] = v(D,:method_missing)
p r
