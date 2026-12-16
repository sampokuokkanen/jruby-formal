# T resumes its unborn fiber while another thread kills it. Either may win,
# but neither may hang or fail with a queue error.
rounds = Integer(ARGV.first || 2000)
errors = Hash.new(0)
hangs = 0
rounds.times do
  q = Queue.new
  t = Thread.new do
    f = Fiber.new { :ran }
    q << f
    Thread.pass
    begin
      f.resume
    rescue FiberError => e
      e.message  # dead fiber called: the kill won
    end
  end
  f = q.pop
  k = Thread.new { begin; f.kill; :killed; rescue => e; errors["kill #{e.class}: #{e.message}"] += 1; end }
  unless t.join(5) && k.join(5)
    hangs += 1
    t.kill; k.kill
    next
  end
  begin
    t.value
  rescue => e
    errors["resume #{e.class}: #{e.message}"] += 1
  end
end
p rounds: rounds, hangs: hangs, errors: errors
