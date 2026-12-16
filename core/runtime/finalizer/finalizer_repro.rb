# Several threads call ObjectSpace.define_finalizer on the same object at once, each with its own
# proc. At exit every finalizer must run once. Prints how many ran, per round (child processes).
#   ruby finalizer_repro.rb [ROUNDS] [THREADS]
rounds = Integer(ARGV[0] || 30); n = Integer(ARGV[1] || 8)
child = <<~RUBY
  $stdout.sync = true
  o = Object.new
  go = false
  ts = Array.new(#{n}) { |i| Thread.new { Thread.pass until go; ObjectSpace.define_finalizer(o, proc { puts "fin" }) } }
  go = true
  ts.each(&:join)
RUBY
counts = Array.new(rounds) { IO.popen([RbConfig.ruby, "-e", child], err: File::NULL, &:read).lines.count("fin\n") }
p threads: n, finalizer_runs_per_round: counts.tally.sort.to_h
