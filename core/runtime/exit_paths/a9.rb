t = Thread.new { sleep }; at_exit { p alive_in_at_exit: t.alive?, status: t.status }
