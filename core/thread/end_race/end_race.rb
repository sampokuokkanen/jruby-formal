# Kill or raise into a thread at a random moment around its end. After join, check:
#   the ensure ran to completion, status/alive?/value agree with how it ended,
#   a raise either came out of join or was dropped (thread had already finished), never elsewhere.
#   ruby end_race.rb [ROUNDS]
$stdout.sync = true
Thread.report_on_exception = false
rounds = Integer(ARGV[0] || 20000)
anom = Hash.new(0); ex = {}
bad = ->(k, d) { anom[k] += 1; ex[k] ||= d }
stray = 0
rounds.times do |i|
  log = []
  work = i % 7
  t = Thread.new do
    begin
      x = 0; (work * 50).times { x += 1 }
      log << :body_done
      :value
    ensure
      log << :ensure_start
      y = 0; 20.times { y += 1 }
      log << :ensure_end
    end
  end
  kind = %i[kill raise both pass][i % 4]
  (i % 13).times { Thread.pass }
  begin
    case kind
    when :kill then t.kill
    when :raise then t.raise(RuntimeError, "r#{i}")
    when :both then t.raise(RuntimeError, "r#{i}"); t.kill
    when :pass then nil
    end
  rescue => e
    bad.(:"raiser_got_#{e.class}", e.message)
  end
  res = begin
    t.join(5) ? [:joined, t.value] : [:hang]
  rescue RuntimeError => e
    e.message == "r#{i}" ? [:raised] : (bad.(:wrong_message, e.message); [:raised])
  rescue Exception => e
    bad.(:"join_#{e.class}", e.message); [:other]
  end
  if res == [:hang]
    bad.(:hang, "#{kind} #{log}"); next
  end
  bad.(:alive_after_join, kind) if t.alive?
  bad.(:status, "#{kind} #{t.status.inspect}") unless t.status == false || t.status.nil?
  if log.include?(:ensure_start) && !log.include?(:ensure_end)
    # CRuby also cuts an ensure short when the raise/kill lands inside it; count, compare totals
    anom[:"ensure_cut_#{kind}"] += 1
  end
  bad.(:no_ensure, "#{kind} #{log}") unless log.include?(:ensure_start)
  bad.(:value_after_kill, res.inspect) if kind == :kill && res[0] == :joined && !log.include?(:body_done) && res[1] != nil
  bad.(:status_nil_but_joined_ok, kind) if t.status.nil? && res[0] == :joined && kind == :pass
end
puts "rounds #{rounds}"
anom.sort.each { |k, n| puts "  #{k}: #{n}  #{ex[k]}" }
