# A thread is killed while its ensure clause blocks. At exit the VM must still end it.
t = Thread.new { begin; sleep; ensure; sleep; end }
sleep 0.2
t.kill
sleep 0.2
p status: t.status
