# A suspended fiber is dropped and collected. Its ensure clause must not run
# beside the thread that owned it (CRuby never runs it).
log = Queue.new
main = Thread.current
# no local holds the fiber, or its own block would keep it reachable
make = -> {
  Fiber.new do
    Fiber.yield
  ensure
    log << [:ensure, Thread.current == main]
  end.resume
  nil
}
20.times { make.() }
deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 5
while log.empty? && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
  GC.start
  Array.new(100_000) { Object.new }
  sleep 0.05
end
out = []
out << log.pop until log.empty?
p ensure_ran: out.size, first: out.first
