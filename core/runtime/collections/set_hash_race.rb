Thread.report_on_exception = false
res = Hash.new(0)
200.times do
  s = Set.new; go = false
  wins = 6.times.map { Thread.new { Thread.pass until go; (1..300).count { |i| s.add?(i) } } }.tap { go = true }.map(&:value)
  res[:add_wins_wrong] += 1 unless wins.sum == 300
  res[:size_wrong] += 1 unless s.size == 300
  go = false
  dels = 6.times.map { Thread.new { Thread.pass until go; (1..300).count { |i| s.delete?(i) } } }.tap { go = true }.map(&:value)
  res[:delete_wins_wrong] += 1 unless dels.sum == 300
  h = {}; go = false
  6.times.map { |t| Thread.new { Thread.pass until go; 300.times { |i| h[[t, i]] = i } } }.tap { go = true }.each(&:join)
  res[:hash_lost] += 1 unless h.size == 1800
rescue => e
  res[e.class] += 1
end
p res
