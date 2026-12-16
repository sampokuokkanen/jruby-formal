# Differential fuzzer for fiber control flow: resume, transfer, yield, raise, kill.
# Each case is a random script per fiber, run in its own thread. Prints one trace line per case.
#   ruby fiber_fuzz.rb SEED COUNT        compare the output of two Rubies with diff
#   ruby fiber_fuzz.rb SEED COUNT CASE   run one case only, printing its script
$stdout.sync = true
seed, count, only = Integer(ARGV[0] || 1), Integer(ARGV[1] || 200), ARGV[2]&.to_i
NFIB = 3
NOKILL = ENV["NOKILL"] # skip kill ops, to look past the known kill differences

def gen(rng)
  ops = lambda do
    Array.new(rng.rand(1..4)) do
      case rng.rand(10)
      when 0..2 then [:resume, rng.rand(NFIB)]
      when 3..4 then [:transfer, rng.rand(NFIB + 1)] # NFIB = root
      when 5..6 then [:yield]
      when 7 then [:raise]
      when 8 then NOKILL ? [:alive, rng.rand(NFIB)] : [:kill, rng.rand(NFIB)]
      else [:alive, rng.rand(NFIB)]
      end
    end
  end
  { root: ops.(), fibers: Array.new(NFIB) { ops.() } }
end

def run_case(script)
  log = []
  fibers = []
  root = Fiber.current
  target = ->(i) { i == NFIB ? root : fibers[i] }
  exec = lambda do |who, list|
    list.each_with_index do |(op, arg), k|
      tag = "#{who}.#{k}#{op}#{arg}"
      begin
        r = case op
            when :resume then target.(arg).resume(tag)
            when :transfer then target.(arg).transfer(tag)
            when :yield then Fiber.yield(tag)
            when :raise then raise "boom #{tag}"
            when :kill then (k = target.(arg).kill).equal?(target.(arg)) ? :self : k
            when :alive then target.(arg).alive?
            end
        r = :fiber if r.is_a?(Fiber)
        log << "#{tag}=#{r.inspect}"
      rescue FiberError, RuntimeError => e
        log << "#{tag}!#{e.message}"
      end
    end
  end
  NFIB.times do |i|
    fibers << Fiber.new { |*a| log << "f#{i}<#{a.inspect}"; exec.("f#{i}", script[:fibers][i]); :"end#{i}" }
  end
  begin
    exec.("r", script[:root])
  rescue Exception => e
    log << "root escaped #{e.class}: #{e.message}"
  end
  log << "alive=#{fibers.map(&:alive?).inspect}"
  log.join(" ")
end

rng = Random.new(seed)
count.times do |n|
  script = gen(rng)
  next if only && n != only
  p script if only
  res = nil
  t = Thread.new do
    res = begin
      run_case(script)
    rescue Exception => e
      "thread escaped #{e.class}: #{e.message}"
    end
  end
  res = "HANG" unless t.join(3)
  t.kill unless res != "HANG"
  puts "#{n}: #{res}"
end
