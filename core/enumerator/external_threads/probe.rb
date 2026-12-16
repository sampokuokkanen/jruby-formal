# Enumerator#next and friends across threads. Prints one line per case.
Thread.report_on_exception = false
def c(label) = puts("#{label}: #{(begin; yield; rescue Exception => e; "#{e.class}: #{e.message[0, 60]}"; end).inspect}")
c("next in A then next in B") { e = [1, 2, 3].each; a = Thread.new { e.next }.value; b = Thread.new { e.next }.value; [a, b] }
c("next main then thread") { e = [1, 2, 3].each; a = e.next; b = Thread.new { e.next }.value; [a, b] }
c("peek main, next thread") { e = [1, 2, 3].each; a = e.peek; b = Thread.new { e.next }.value; [a, b] }
c("rewind from other thread") { e = [1, 2, 3].each; e.next; Thread.new { e.rewind }.join; e.next }
c("StopIteration result") { e = Enumerator.new { |y| y << 1; :done }; e.next; begin; e.next; rescue StopIteration => s; s.result; end }
c("next after thread died") { e = [1, 2, 3].each; Thread.new { e.next }.join; e.next }
c("concurrent next 8 threads") {
  e = (1..2000).each; got = Queue.new; errs = Queue.new
  8.times.map { Thread.new { loop { begin; got << e.next; rescue StopIteration; break; rescue => x; errs << x.class; break; end } } }.each(&:join)
  vals = []; vals << got.pop until got.empty?
  ers = []; ers << errs.pop until errs.empty?
  [vals.size, vals.uniq.size == vals.size, ers.tally]
}
c("next inside Fiber then main") { e = [1, 2].each; a = Fiber.new { e.next }.resume; [a, e.next] }
c("generator with Fiber.yield inside") { e = Enumerator.new { |y| y << Fiber.yield(1) rescue y << $!.class }; e.next }
c("lazy next across threads") { e = (1..Float::INFINITY).lazy.map { _1 * 2 }; a = e.next; b = Thread.new { e.next }.value; [a, b] }
c("size of enumerator in thread") { e = [1,2,3].each_slice(2); Thread.new { e.size }.value }
c("next_values / feed") { e = [1, 2].map; x = e.next; e.feed :f; e.next; begin; e.next; rescue StopIteration => s; s.result; end }
c("feed from other thread") { e = [1, 2].map; e.next; Thread.new { e.feed :g }.join; e.next; begin; e.next; rescue StopIteration => s; s.result; end }
