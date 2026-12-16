# 8 threads puts to $stdout (sync = true). CRuby writes the line and "\n" in one writev under
# fptr->write_lock, so lines never tear. JRuby writes them separately. Run: ruby stdout_puts_repro.rb | grep -cvE "^t[0-9]+-[0-9]+-x+-end$"
$stdout.sync = true
8.times.map { |t| Thread.new { 2000.times { |i| puts "t#{t}-#{i}-#{"x" * 40}-end" } } }.each(&:join)
