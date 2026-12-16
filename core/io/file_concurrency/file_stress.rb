# File-level operations from many threads at once. Oracles per case below.
require "tmpdir"; require "tempfile"; require "fileutils"
Thread.report_on_exception = false
N = 8; R = Integer(ARGV[0] || 30)
dir = Dir.mktmpdir("fc")
res = Hash.new(0)
R.times do |r|
  # EXCL: exactly one thread creates the file
  path = File.join(dir, "excl#{r}")
  wins = N.times.map { Thread.new { begin; File.open(path, File::WRONLY | File::CREAT | File::EXCL) { :won }; rescue => e; e.class; end } }.map(&:value)
  res[:excl_bad] += 1 unless wins.count(:won) == 1 && (wins - [:won]).uniq == [Errno::EEXIST]
  # flock counter: read-increment-write under LOCK_EX, separate File objects per thread
  cpath = File.join(dir, "cnt#{r}"); File.write(cpath, "0")
  N.times.map { Thread.new { 20.times { File.open(cpath, "r+") { |f| f.flock(File::LOCK_EX); v = f.read.to_i; f.rewind; f.write((v + 1).to_s); f.flush; f.truncate(f.pos) } } } }.each(&:join)
  res[:flock_lost] += 1 unless File.read(cpath).to_i == N * 20
  # flock LOCK_NB: only one holder at a time
  lpath = File.join(dir, "lock#{r}"); File.write(lpath, ""); holders = 0; maxh = 0; m = Mutex.new
  N.times.map { Thread.new { 20.times { File.open(lpath) { |f| if f.flock(File::LOCK_EX | File::LOCK_NB); m.synchronize { holders += 1; maxh = [maxh, holders].max }; sleep 0.0005; m.synchronize { holders -= 1 }; f.flock(File::LOCK_UN); end } } } }.each(&:join)
  res[:flock_nb_overlap] += 1 if maxh > 1
  # Tempfile / mktmpdir names unique
  tfs = N.times.map { Thread.new { 5.times.map { Tempfile.create("x", dir) { |f| f.path } } } }.flat_map(&:value)
  res[:tempfile_dup] += 1 unless tfs.uniq.size == tfs.size
  tds = N.times.map { Thread.new { 5.times.map { Dir.mktmpdir("y", dir) } } }.flat_map(&:value)
  res[:mktmpdir_dup] += 1 unless tds.uniq.size == tds.size
  # FileUtils.mkdir_p same deep path
  deep = File.join(dir, "d#{r}", "a", "b", "c")
  errs = N.times.map { Thread.new { begin; FileUtils.mkdir_p(deep); nil; rescue => e; e.class; end } }.map(&:value).compact
  res[:mkdir_p_err] += 1 unless errs.empty? && Dir.exist?(deep)
  # rename race: one wins
  src = File.join(dir, "src#{r}"); File.write(src, "s")
  ren = N.times.map { |i| Thread.new { begin; File.rename(src, File.join(dir, "dst#{r}_#{i}")); :ok; rescue => e; e.class; end } }.map(&:value)
  res[:rename_bad] += 1 unless ren.count(:ok) == 1
end
p rounds: R, result: res
FileUtils.rm_rf(dir)
