# Methods JRuby calls through rb_check_funcall by name (Time zone hooks, fiber scheduler hooks, ...)
# get the receiver's class as frame class. A super inside a define_method body then starts from the wrong place.
class Zone
  def local_to_utc(t) = Time.utc(t.year, t.mon, t.day, t.hour - 1, t.min, t.sec)
  def utc_to_local(t) = Time.utc(t.year, t.mon, t.day, t.hour + 1, t.min, t.sec)
end

module Wrap
  define_method(:local_to_utc) { |t| super(t) }
end

def try(label)
  p label => yield.hour
rescue Exception => e
  p label => "#{e.class}: #{e.message[0, 70]}"
end

Zone.prepend(Wrap)
try("prepended define_method super") { Time.new(2000, 1, 1, 12, 0, 0, Zone.new) }

class Zone2
  def local_to_utc(t) = Time.utc(t.year, t.mon, t.day, t.hour - 1, t.min, t.sec)
  define_method(:utc_to_local) { |t| Time.utc(t.year, t.mon, t.day, t.hour + 1, t.min, t.sec) }
end
class SubZone < Zone2
  define_method(:local_to_utc) { |t| super(t) }
end
z = SubZone.new
def z.extra = 1 # singleton class
try("singleton receiver, define_method super") { Time.new(2000, 1, 1, 12, 0, 0, z) }
try("same, direct call") { z.local_to_utc(Time.utc(2000, 1, 1, 12)) }
