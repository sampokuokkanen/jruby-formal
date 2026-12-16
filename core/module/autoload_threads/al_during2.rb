$stdout.sync = true
dir = File.expand_path(".")
File.write("#{dir}/slow_auto2.rb", "module SlowAuto2; X = 1; sleep 0.6; Y = 2; end\n")
Object.autoload(:SlowAuto2, "#{dir}/slow_auto2.rb")
l = Thread.new { SlowAuto2 }
sleep 0.2
def q(label)
  t = Time.now
  v = begin; yield; rescue Exception => e; e.class; end
  puts "#{label}: #{v.inspect} (#{(Time.now - t) > 0.2 ? 'blocked' : 'immediate'})"
end
Thread.new {
  q("const_source_location") { Object.const_source_location(:SlowAuto2)&.then { |f, l| [File.basename(f), l] } }
  q("const_get(:SlowAuto2, false).constants") { Object.const_get(:SlowAuto2, false).constants }
  q("Object.constants then const_get") { Object.const_get(:SlowAuto2).constants }
}.join
l.join
