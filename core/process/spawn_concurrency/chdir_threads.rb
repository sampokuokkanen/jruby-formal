# Dir.chdir with a block in one thread while another thread calls Dir.chdir: CRuby warns
# "conflicting chdir during another chdir block" (3.x) / raises RuntimeError for chdir in another thread (4.0?).
$stderr.sync = true
r = []
t = Thread.new { Dir.chdir("/tmp") { sleep 0.3; r << [:block_pwd, Dir.pwd] } }
sleep 0.1
r << [:other_chdir, (Dir.chdir("/") rescue "#{$!.class}: #{$!.message}")]
r << [:other_chdir_block, (Dir.chdir("/usr") { Dir.pwd } rescue "#{$!.class}: #{$!.message}")]
t.join
r << [:main_pwd_after, Dir.pwd]
r << [:fchdir_in_thread, (Thread.new { Dir.chdir(Dir.home) { Dir.pwd == Dir.home } }.value rescue $!.class)]
p r
