q = Queue.new; t = Thread.new { q.pop }; at_exit { q << 1; p joined: t.join(1)&.status.inspect }
