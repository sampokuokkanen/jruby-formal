# Thread#raise into a thread that keeps switching between its root fiber and a child fiber.
# The raise may land in either fiber, but only one of them may run at a time, so the values
# the child yields must stay in order, only Err may come out, and the thread must keep going.
Err = Class.new(StandardError)
seconds = Float(ARGV.first || 10)

$progress = 0
in_fiber = 0
in_root = 0
started = false

t = Thread.new do
  Thread.handle_interrupt(Err => :never) do
    started = true
    loop do
      begin
        Thread.handle_interrupt(Err => :immediate) do
          n = 0
          f = Fiber.new do
            i = 0
            begin
              loop { i += 1; Fiber.yield i }
            rescue Err
              in_fiber += 1
              # The root fiber waits for us now, so it must not make progress meanwhile
              seen = $progress
              20_000.times { Thread.pass if $progress != seen }
              $overlap = "root fiber ran while the child handled the raise" if $progress != seen
              raise
            end
          end
          loop do
            v = f.resume
            n += 1
            $progress += 1
            raise $overlap if $overlap
            raise "out of order: got #{v}, expected #{n}" unless v == n
          end
        end
      rescue Err
        in_root += 1
      end
    end
  end
end

Thread.pass until started
raises = 0
stalled = false
now = -> { Process.clock_gettime(Process::CLOCK_MONOTONIC) }
deadline = now.() + seconds
last_check = now.()
last_progress = $progress
while now.() < deadline && t.alive?
  t.raise Err
  raises += 1
  # let the thread do some switches before the next raise, and notice when it stops
  target = $progress + 1 + rand(20)
  waited = now.()
  Thread.pass while $progress < target && t.alive? && now.() - waited < 2
  if $progress < target && t.alive?
    stalled = true
    break
  end
end

puts "raises #{raises}, landed in fiber #{in_fiber}, rescued in root #{in_root}, resumes #{$progress}"
if stalled
  puts "BUG: thread stopped making progress (status #{t.status})"
  puts t.backtrace&.first(12)
elsif t.alive?
  puts "ok"
else
  begin
    t.join
    puts "thread ended without error"
  rescue Exception => e
    puts "BUG: #{e.class}: #{e.message}"
    puts e.backtrace.first(8)
  end
end
t.kill
