# Enumerator#rewind abandons the fiber running the iteration.
log = Queue.new
main = Thread.current
e = Enumerator.new do |y|
  begin
    y << 1
    y << 2
  ensure
    log << [:ensure_start, Thread.current == main]
    sleep 0.2
    log << :ensure_end
  end
end
e.next
e.rewind
log << :after_rewind
sleep 0.5
out = []
out << log.pop until log.empty?
p out
