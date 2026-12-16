# Threads touch an autoloaded constant at once while its file loads slowly. Each must see the
# finished module (all methods, constants), the file loads once, no NameError.
Thread.report_on_exception = false
dir = File.expand_path(ARGV[0] || ".")
rounds = 40; res = Hash.new(0)
rounds.times do |r|
  name = "Auto#{r}"
  File.write("#{dir}/auto#{r}.rb", <<~RUBY)
    $loads[#{r}] += 1
    module #{name}
      A = 1
      sleep 0.02
      def self.m1 = 1
      class Inner; end
      sleep 0.02
      def self.m2 = 2
      B = 2
    end
  RUBY
  $loads ||= Hash.new(0)
  Object.autoload(name.to_sym, "#{dir}/auto#{r}.rb")
  go = false
  ts = 8.times.map { Thread.new { Thread.pass until go
    begin
      m = Object.const_get(name)
      [m.respond_to?(:m2), defined?(m::B) ? true : false, (m::Inner rescue nil) ? true : false]
    rescue Exception => e
      e.class
    end } }
  go = true
  ts.map(&:value).each { |v| v == [true, true, true] ? res[:ok] += 1 : res[v.inspect] += 1 }
  res[:loaded_twice] += 1 if $loads[r] != 1
  # nested: autoload inside a module, accessed via Mod::Const and via const_get with inherit
end
p res
