# While thread L is inside an autoload (file sleeps), another thread asks about the constant.
# Prints what each query returns and how long it blocked.
$stdout.sync = true
dir = File.expand_path(".")
File.write("#{dir}/slow_auto.rb", "module SlowAuto; X = 1; sleep 0.6; Y = 2; end\n")
Object.autoload(:SlowAuto, "#{dir}/slow_auto.rb")
l = Thread.new { SlowAuto }
sleep 0.2
def q(label)
  t = Time.now
  v = begin; yield; rescue Exception => e; e.class; end
  puts "#{label}: #{v.inspect} (#{(Time.now - t) > 0.2 ? 'blocked' : 'immediate'})"
end
Thread.new {
  q("defined?") { defined?(SlowAuto) }
  q("const_defined?") { Object.const_defined?(:SlowAuto) }
  q("autoload?") { Object.autoload?(:SlowAuto)&.then { File.basename(_1) } }
  q("constants include") { Object.constants.include?(:SlowAuto) }
  q("const_source_location") { Object.const_source_location(:SlowAuto)&.then { |f, l| [File.basename(f), l] } }
  q("SlowAuto::Y") { SlowAuto::Y }
}.join
l.join
q("after: autoload?") { Object.autoload?(:SlowAuto) }
