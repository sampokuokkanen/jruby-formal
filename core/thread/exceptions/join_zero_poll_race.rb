# Polling join(0) while the thread dies. Before the isAlive()-first read order in joinCommon, JRuby
# returned the thread without raising 1-11 times per 5000; with the fix and on CRuby 4.0.10: 0.
n = 0
5000.times do
  t = Thread.new { Thread.current.report_on_exception = false; raise NotImplementedError }
  begin
    nil until t.join(0)
    n += 1
  rescue NotImplementedError
  end
end
p misses: n
