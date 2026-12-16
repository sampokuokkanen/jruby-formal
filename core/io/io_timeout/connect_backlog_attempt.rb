require "socket"
srv = Socket.new(:INET, :STREAM); srv.bind(Addrinfo.tcp("127.0.0.1", 0)); srv.listen(1)
port = srv.local_address.ip_port
held = []
20.times { s = Socket.new(:INET, :STREAM); begin; s.connect_nonblock(Addrinfo.tcp("127.0.0.1", port)); rescue IO::WaitWritable, Errno::EISCONN; end; held << s }
sleep 0.2
def m(label)
  t0 = Time.now; r = begin; yield; :connected; rescue Exception => e; e.class; end
  p [label, r, (Time.now - t0).round(1)]
end
m("TCPSocket connect_timeout") { TCPSocket.new("127.0.0.1", port, connect_timeout: 0.5) }
m("Socket.tcp connect_timeout") { Socket.tcp("127.0.0.1", port, connect_timeout: 0.5) }
m("Addrinfo#connect timeout") { Addrinfo.tcp("127.0.0.1", port).connect(timeout: 0.5) }
