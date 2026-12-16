# Core collections from threads

`set_hash_race.rb`: 6 threads `Set#add?` / `Set#delete?` the same 300 elements (exactly one winner each) and store distinct keys into one `Hash`. CRuby: all correct (GVL). JRuby: wrong winner counts in about 70 of 200 rounds, lost `Hash` entries in 153 of 200, no exception.

Not counted as a finding: JRuby documents `Array`, `Hash` (and so `Set`, which is built on it) as not thread-safe and points to concurrent-ruby. Listed so it is not rediscovered. `ObjectSpace::WeakKeyMap` (candidate C) is the same question.
