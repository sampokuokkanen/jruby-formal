$stdout.sync = true
log = Queue.new
%w[normal kill raise].each do |how|
  t = Thread.new do
    f = Fiber.new do
      Fiber.yield
    ensure
      log << [how, :fiber_ensure, Thread.current == t]
    end
    f.resume
    case how
    when "kill" then Thread.current.kill
    when "raise" then raise "die"
    end
  end
  t.report_on_exception = false
  t.join rescue nil
end
sleep 1
r = []; r << log.pop until log.empty?
p r
