# module_function then define_method: CRuby makes the instance method private and adds a public
# singleton copy. JRuby keeps Visibility.MODULE_FUNCTION on the instance method: it can be called
# publicly, respond_to? is true, instance_methods lists it, public_methods and private_* do not.
module M
  module_function
  define_method(:a) { :a }
end
o = Object.new.extend(M)
p public_call: (o.a rescue $!.class), respond_to: o.respond_to?(:a), public_methods: o.public_methods.include?(:a),
  instance_methods: M.instance_methods(false), method_vis: (o.method(:a).then { |m| [m.public?, m.private?] } rescue $!.class)
