# Fiber#kill on the current fiber must mark it killed first (CRuby: rb_fiber_m_kill sets fiber->killed).
# A second kill then returns false, also from the fiber's own ensure, which keeps running.
log = []
f = Fiber.new do
  Fiber.current.kill
ensure
  log << [:ensure_kill, Fiber.current.kill]
  log << :ensure_end
end
f.resume
log << [:outside_kill, f.kill]
p log
