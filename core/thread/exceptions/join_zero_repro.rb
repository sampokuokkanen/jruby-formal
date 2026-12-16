# Thread#join(0) (or any timeout <= 0) on a thread that already died with an exception must re-raise
# it, like join(0.01) and join. JRuby returns the thread: the timeout <= 0 shortcut skips exitingException.
def mk = Thread.new { Thread.current.report_on_exception = false; raise "jt" }.tap { sleep 0.05 }
p join0: (mk.join(0) rescue $!.message), join_small: (mk.join(0.01) rescue $!.message), join_1: (mk.join(1) rescue $!.message), join_nil: (mk.join(nil) rescue $!.message), value: (mk.value rescue $!.message)
t = Thread.new { Thread.current.report_on_exception = false; sleep 0.05; raise "late" }
p join0_alive: (t.join(0) rescue $!.message).class, then_join: (t.join rescue $!.message)
