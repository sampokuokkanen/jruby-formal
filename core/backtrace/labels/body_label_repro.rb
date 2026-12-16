# Labels of class and module bodies. Run as the main script (compiled by default) or with -X+C:
# JRuby swaps them, <module:Kls> for a class and <class:Mod> for a module. With -X-C, or in a
# required file, they are right.
class Kls; L = caller_locations(0,1)[0].label; end
module Mod; L = caller_locations(0,1)[0].label; end
class Kls2 < String; L = caller_locations(0,1)[0].label; end
class << Object.new; $sl = caller_locations(0,1)[0].label; end
module Outer; class Inner; L = caller_locations(0,1)[0].label; end; end
p kls: Kls::L, mod: Mod::L, kls2: Kls2::L, sclass: $sl, inner: Outer::Inner::L, raised: (begin; class Kls; raise "x"; end; rescue => e; e.backtrace[0][/'.*'/]; end)
