# Oracle fuzzer for fibers under cross-thread pressure. Thread T runs a random fiber script;
# after every switch each fiber checks Thread.current, Fiber.current, its fiber local and its
# Fiber storage. Thread X meanwhile raises into T and calls fiber methods on T's fibers from
# outside, which must raise FiberError (alive? excepted). Anything else is an anomaly.
#   ruby thread_fuzz.rb SEED ROUNDS [XOPS]   XOPS: comma list of raise,tkill,resume,transfer,fraise,kill,alive
$stdout.sync = true
seed, rounds = Integer(ARGV[0] || 1), Integer(ARGV[1] || 300)
XOPS = (ARGV[2] || "raise,resume,transfer,fraise,alive").split(",").map(&:to_sym)
NFIB = 3
PRESTART = ENV["PRESTART"] # start every fiber before X begins, so X never sees an unborn one (known #2, #3)
class Poke < StandardError; end

anomalies = Hash.new(0)
examples = {}
note = lambda do |kind, detail|
  anomalies[kind] += 1
  examples[kind] ||= detail
end

def gen(rng)
  ops = -> { Array.new(rng.rand(1..5)) {
    case rng.rand(8)
    when 0..2 then [:resume, rng.rand(NFIB)]
    when 3..4 then [:transfer, rng.rand(NFIB + 1)]
    when 5..6 then [:yield]
    else [:pass]
    end } }
  { root: ops.(), fibers: Array.new(NFIB) { ops.() } }
end

rng = Random.new(seed)
rounds.times do |round|
  script = gen(rng)
  xrng = Random.new(rng.rand(1 << 30))
  fibers = []
  ready = false
  t = Thread.new do
    me = Thread.current
    root = Fiber.current
    Thread.current[:who] = :root
    Fiber[:who] = :root
    check = lambda do |who, fiber|
      note.(:thread_current, "#{who} saw #{Thread.current.inspect}") unless Thread.current.equal?(me)
      note.(:fiber_current, "#{who}") unless Fiber.current.equal?(fiber)
      note.(:fiber_local, "#{who} saw #{Thread.current[:who].inspect}") unless Thread.current[:who] == who
      note.(:fiber_storage, "#{who} saw #{Fiber[:who].inspect}") unless Fiber[:who] == who
    end
    target = ->(i) { i == NFIB ? root : fibers[i] }
    exec = lambda do |who, list, fiber|
      list.each do |op, arg|
        begin
          case op
          when :resume then target.(arg).resume
          when :transfer then target.(arg).transfer
          when :yield then Fiber.yield
          when :pass then Thread.pass
          end
        rescue FiberError, Poke
        rescue => e
          note.(:"t_#{e.class}", "#{who} #{op}#{arg}: #{e.message}")
        end
        check.(who, fiber)
      end
    end
    NFIB.times do |i|
      fibers << Fiber.new do
        Thread.current[:who] = :"f#{i}"
        Fiber[:who] = :"f#{i}"
        Fiber.yield if PRESTART
        exec.(:"f#{i}", script[:fibers][i], fibers[i])
      end
    end
    fibers.each(&:resume) if PRESTART
    ready = true
    begin
      exec.(:root, script[:root], root)
    rescue Poke
    end
    check.(:root, root)
    :ok
  rescue Poke
    :ok
  rescue Exception => e
    note.(:"t_escaped_#{e.class}", e.message)
    :escaped
  end
  Thread.pass until ready || !t.alive?
  x = Thread.new do
    6.times do
      break unless t.alive?
      f = fibers[xrng.rand(NFIB)]
      op = XOPS[xrng.rand(XOPS.size)]
      begin
        case op
        when :raise then t.raise(Poke)
        when :tkill then t.kill
        when :resume then f.resume; note.(:x_resume_ok, "")
        when :transfer then f.transfer; note.(:x_transfer_ok, "")
        when :fraise then f.raise(Poke); note.(:x_fraise_ok, "")
        when :kill then f.kill
        when :alive then f.alive?
        end
      rescue FiberError => e
        # state errors come before the thread check in CRuby too
        # any FiberError is fine: CRuby also checks fiber state before the thread
      rescue Poke
        note.(:x_got_poke, op.to_s)
      rescue => e
        note.(:"x_#{op}_#{e.class}", e.message)
      end
      Thread.pass if xrng.rand(2) == 0
    end
  end
  x.join(3) or note.(:x_hang, "round #{round}")
  unless t.join(3)
    note.(:t_hang, "round #{round} #{script.inspect}")
    t.kill
  end
end
puts "seed #{seed} rounds #{rounds} xops #{XOPS.join(',')}"
anomalies.each { |k, n| puts "  #{k}: #{n}  e.g. #{examples[k]}" }
puts "  none" if anomalies.empty?
