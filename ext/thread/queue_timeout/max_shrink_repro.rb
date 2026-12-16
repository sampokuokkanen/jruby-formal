# SizedQueue#max= shrinks below the current length; a push must still see the queue as full.
# CRuby: push(x, true) raises "queue full", timeout pushes return nil, size stays 3.
$stdout.sync = true

def fresh
  q = SizedQueue.new(3)
  3.times { |i| q << i }
  q.max = 1
  q
end

{
  "push(x, true)"         => ->(q) { q.push(:x, true) },
  "push(x, timeout: 0)"   => ->(q) { q.push(:x, timeout: 0) },
  "push(x, timeout: 0.1)" => ->(q) { q.push(:x, timeout: 0.1) },
}.each do |label, op|
  q = fresh
  t = Thread.new { op.(q) rescue $! }
  if t.join(2)
    r = t.value
    r = r.equal?(q) ? "self" : r.inspect
    puts "#{label}: #{r}, size #{q.size}"
  else
    puts "#{label}: HUNG, size #{q.size}"
    t.kill
  end
end
