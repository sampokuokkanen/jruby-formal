Thread.report_on_exception = false
errs = Hash.new(0); bad = 0
encs = Encoding.name_list.grep(/\A(ISO-8859|Windows-12|EUC|Shift_JIS|UTF-16|UTF-32|IBM|KOI8|CP)/i).first(40)
200.times do
  go = false
  ts = Array.new(8) { |i| Thread.new { Thread.pass until go
    encs.rotate(i * 5).each { |e| s = "abcé".encode(e, undef: :replace) rescue (errs[$!.class] += 1; next)
      bad += 1 unless s.encode("UTF-8", undef: :replace).start_with?("abc")
      Encoding::Converter.new("UTF-8", e) rescue errs[$!.class] += 1
      Encoding.find(e) } } }
  go = true; ts.each(&:join)
end
p bad: bad, errs: errs
