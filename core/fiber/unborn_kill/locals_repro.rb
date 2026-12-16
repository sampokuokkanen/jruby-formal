# Another thread kills T's unborn fiber. T's own fiber locals must stay.
q1, q2 = Queue.new, Queue.new
t = Thread.new do
  Thread.current[:k] = :mine
  q1 << Fiber.new { :never }
  q2.pop
  Thread.current[:k]
end
f = q1.pop
p kill: f.kill, alive: f.alive?
q2 << :go
p t_local: t.value
p t_local_from_outside: (t[:k] rescue $!)
