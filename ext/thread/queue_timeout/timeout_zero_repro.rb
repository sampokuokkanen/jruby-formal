# Two threads race for one item (pop) or one free slot (push).
# A call with timeout: 0 must never block. A round where it does not return within 2s counts as a hang.
#   ruby timeout_zero_repro.rb pop|push [rounds]
$stdout.sync = true
mode = ARGV[0] || "pop"
rounds = Integer(ARGV[1] || 2000)
hangs = 0
rounds.times do
  go = false
  if mode == "pop"
    q = Queue.new
    q << :item
    other = Thread.new { Thread.pass until go; q.pop }
    zero = Thread.new { Thread.pass until go; q.pop(timeout: 0) }
  else
    q = SizedQueue.new(1)
    other = Thread.new { Thread.pass until go; q.push(:other) }
    zero = Thread.new { Thread.pass until go; q.push(:zero, timeout: 0) }
  end
  go = true
  if zero.join(2).nil?
    hangs += 1
    mode == "pop" ? q << :unstick : q.pop
    zero.join
  end
  # free the other thread if it is still blocked
  until other.join(0.01)
    mode == "pop" ? q << :done : q.pop
  end
end
puts "#{mode}: rounds #{rounds} hangs #{hangs}"
