# After write_nonblock, the fd stays O_NONBLOCK (in CRuby too). A later blocking IO#syswrite or
# BasicSocket#send must still wait until it can write (CRuby: rb_io_wait_writable on EAGAIN).
# JRuby raises Errno::EAGAIN. No fiber scheduler involved.
require "socket"
[["IO#syswrite", IO.pipe, :syswrite], ["UNIXSocket#send", UNIXSocket.pair, :send]].each do |name, (r, w), m|
  loop { w.write_nonblock("x" * 65536) } rescue IO::WaitWritable # buffer full, fd now non-blocking
  reader = Thread.new { sleep 0.1; 40.times { r.read_nonblock(65536) rescue sleep 0.005 } }
  res = begin
    m == :send ? w.send("y" * 1000, 0) : w.syswrite("y" * 1000)
  rescue SystemCallError => e
    e.class
  end
  reader.join
  puts "#{name}: #{res.inspect}"
end
