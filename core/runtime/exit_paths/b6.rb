m = Mutex.new; Thread.new { m.lock; sleep }; sleep 0.1; at_exit { p locked: m.locked?, try: m.try_lock }
