# After SizedQueue#max= shrinks below the length, a thread blocks in push.
# Queue#clear empties the queue, so the pusher must wake and push (CRuby: clear wakes all pushers).
$stdout.sync = true
q = SizedQueue.new(3)
3.times { |i| q << i }
q.max = 1
pusher = Thread.new { q.push(:pushed) }
Thread.pass until pusher.status == "sleep"
q.clear
if pusher.join(2)
  puts "pusher returned, queue #{q.size} item(s)"
else
  puts "HUNG: pusher still blocked after clear, queue #{q.size} item(s)"
  pusher.kill
end
