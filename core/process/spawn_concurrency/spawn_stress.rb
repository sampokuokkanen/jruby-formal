# Process creation from 8 threads at once. Oracle: every child's output reaches the right thread,
# exit statuses match, no fd leaks into children, no errors.
require "open3"
Thread.report_on_exception = false
N = 8; R = Integer(ARGV[0] || 10)
res = Hash.new(0); errs = Hash.new(0)
R.times do |r|
  out = N.times.map { |i| Thread.new { begin
    a = IO.popen(["sh", "-c", "echo p#{i}; exit #{i}"], &:read); sa = $?.exitstatus
    b, st = Open3.capture2("sh", "-c", "echo c#{i}; exit #{i + 1}")
    c = `echo b#{i}`; sc = $?.exitstatus
    rd, wr = IO.pipe; pid = Process.spawn("sh", "-c", "echo s#{i}; exit #{i + 2}", out: wr); wr.close; d = rd.read; rd.close; _, ss = Process.wait2(pid)
    [a == "p#{i}\n" && sa == i, b == "c#{i}\n" && st.exitstatus == i + 1, c == "b#{i}\n" && sc == 0, d == "s#{i}\n" && ss.exitstatus == i + 2]
  rescue => e; errs[e.class] += 1; nil; end } }.map(&:value)
  out.each { |o| next res[:error] += 1 unless o; %i[popen capture2 backtick spawn].zip(o).each { |k, ok| res[:"#{k}_wrong"] += 1 unless ok } }
end
# fd leak: a pipe opened in one thread must not be inherited by a child spawned in another
r, w = IO.pipe
t = Thread.new { system("sleep 0.5") }
sleep 0.1; w.close
res[:fd_leak_into_child] += 1 unless IO.select([r], nil, nil, 0.3)  # EOF promptly if the child does not hold w
t.join
# $? is thread-local
st = N.times.map { |i| Thread.new { system("sh", "-c", "exit #{i}"); sleep 0.01; $?.exitstatus == i } }.map(&:value)
res[:status_not_thread_local] += 1 unless st.all?
p rounds: R, result: res, errors: errs
