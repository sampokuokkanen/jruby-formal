# Reproduces the define_race.cfg counterexample on real JRuby:
# Parent.define_method reads methodLocation (still Parent), the prepend
# clears Parent's table, then the definer creates a new table on Parent.
# Parent#late then shadows M#late.
#
#   jruby core/module/prepend_origin/define_race_test.rb [rounds]
require "minitest/autorun"

class PrependDefineRaceTest < Minitest::Test
  ROUNDS = Integer(ARGV.first || 20_000)

  M = Module.new do
    def late = [:m, super]
  end

  def test_method_defined_during_first_prepend_stays_below_prepended_module
    ROUNDS.times do |i|
      parent = Class.new
      go = false
      definer = Thread.new do
        Thread.pass until go
        parent.define_method(:late) { :parent }
      end
      go = true
      parent.prepend(M)
      definer.join

      assert_equal [:m, :parent], parent.new.late, "round #{i}"
    end
  end
end
