# Threads share one IO with no close.
#  writers: 8 threads x 2000 lines via puts / write / print / << / syswrite to one pipe (sync and not);
#           reader checks every line is whole (no tearing) and each appears once.
#  readers: 8 threads gets from one pipe fed with numbered lines; each line read exactly once.
#  file:    8 threads write to one File in append mode; same check.
Thread.report_on_exception = false
N = 8; L = 2000
def body(t, i) = "t#{t}-#{i}-" + ("x" * (i % 50 + 20)) + "-end"
def check(label, lines)
  expect = N.times.flat_map { |t| L.times.map { |i| body(t, i) } }
  torn = lines.reject { |l| l =~ /\At\d+-\d+-x+-end\z/ }.size
  p label => { lines: lines.size, torn: torn, missing: (expect - lines).size, dup: lines.size - lines.uniq.size }
end
%i[puts write print append syswrite].product([true, false]).each do |m, sync|
  next if m == :syswrite && !sync
  r, w = IO.pipe; w.sync = sync
  rd = Thread.new { r.read }
  ws = N.times.map { |t| Thread.new { L.times { |i| s = body(t, i)
    case m
    when :puts then w.puts(s)
    when :write then w.write(s, "\n")
    when :print then w.print(s, "\n")
    when :append then w << s << "\n"
    when :syswrite then w.syswrite("#{s}\n")
    end } } }
  ws.each(&:join); w.close
  check("pipe #{m} sync=#{sync}#{' (two-step: tearing allowed)' if m == :append}", rd.value.split("\n"))
end
r, w = IO.pipe
feeder = Thread.new { N.times { |t| L.times { |i| w.puts body(t, i) } }; w.close }
got = Queue.new
rs = N.times.map { Thread.new { while (l = r.gets); got << l.chomp; end } }
rs.each(&:join); feeder.join
lines = []; lines << got.pop until got.empty?
check("pipe concurrent gets", lines)
path = "/tmp/shared_io_#{$$}.txt"
File.open(path, "a") { |f| N.times.map { |t| Thread.new { L.times { |i| f.puts body(t, i) } } }.each(&:join) }
check("file append puts", File.read(path).split("\n")); File.delete(path)
