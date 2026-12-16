# 4 threads call Enumerator#next on one enumerator at once. CRuby: the first caller creates the
# fiber, the others get FiberError ("fiber called across threads"), no value is delivered twice.
# JRuby: kernel/enumerator.rb creates @__generator__ / the generator fiber check-then-act, so racing
# threads each get a generator that restarts the source: values are delivered more than once.
Thread.report_on_exception = false
res = Hash.new(0)
150.times do
  e = Enumerator.new { |y| 20.times { |i| sleep 0.0002; y << i } }; got = Queue.new; go = false
  ts = 4.times.map { Thread.new { Thread.pass until go; loop { begin; got << e.next; rescue StopIteration; break; rescue FiberError; res[:fiber_error_threads] += 1; break; end } } }
  go = true; ts.each(&:join)
  v = []; v << got.pop until got.empty?
  res[:dup_rounds] += 1 if v.size != v.uniq.size
  res[:extra_values] += v.size - v.uniq.size
  res[:lost_rounds] += 1 if v.uniq.size < 20 && v.size >= 20
end
p res
