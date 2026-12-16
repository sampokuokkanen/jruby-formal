# SSLSocket reads and writes inside a fiber scheduler, on a pair connected before the scheduler starts
# (jruby-openssl #380 covers connect). Fiber A waits on the SSL socket, fiber B writes from the peer.
$stdout.sync = true
Warning[:experimental] = false
require_relative "scheduler"
require "socket"
require "openssl"

key = OpenSSL::PKey::RSA.new(2048)
cert = OpenSSL::X509::Certificate.new
cert.version = 2; cert.serial = 1
cert.subject = cert.issuer = OpenSSL::X509::Name.parse("/CN=localhost")
cert.public_key = key.public_key
cert.not_before = Time.now - 60; cert.not_after = Time.now + 3600
cert.sign(key, OpenSSL::Digest::SHA256.new)

def pair(cert, key)
  srv = TCPServer.new("127.0.0.1", 0)
  sctx = OpenSSL::SSL::SSLContext.new; sctx.cert = cert; sctx.key = key
  cctx = OpenSSL::SSL::SSLContext.new; cctx.verify_mode = OpenSSL::SSL::VERIFY_NONE
  t = Thread.new { s = OpenSSL::SSL::SSLSocket.new(srv.accept, sctx); s.accept; s }
  c = OpenSSL::SSL::SSLSocket.new(TCPSocket.new("127.0.0.1", srv.addr[1]), cctx); c.connect
  [c, t.value]
end

CASES = {
  "ssl read(n)" => ->(a) { a.read(2) },
  "ssl readpartial" => ->(a) { a.readpartial(2) },
  "ssl sysread" => ->(a) { a.sysread(2) },
  "ssl gets" => ->(a) { a.gets },
  "ssl read_nonblock+wait" => ->(a) { a.to_io.wait_readable; a.read_nonblock(2) },
}
CASES.each do |name, op|
  a, b = pair(cert, key)
  out = nil
  th = Thread.new do
    Fiber.set_scheduler(Scheduler.new)
    Fiber.schedule { out = begin; op.(a); rescue Exception => e; "#{e.class}: #{e.message[0, 60]}"; end }
    Fiber.schedule { b.write("ab\n") }
  end
  res = th.join(3) ? out.inspect : "HANG"
  unless th.join(0)
    b.write("ab\n") rescue nil; th.join(1) || th.kill
  end
  puts "#{name}: #{res}"
  [a, b].each { |s| s.close rescue nil }
end
