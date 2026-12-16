# Autoload from threads

No model (see also `core/module/prepend_origin` and PR #9877 notes in memory).

- `al_stress.rb` (run from a writable directory): 8 threads touch an autoloaded module while its file loads slowly, 40 rounds. Every thread sees the finished module, the file loads once. Nothing found.
- `al_during.rb`, `al_during2.rb`: queries from another thread while the autoload runs. `defined?`, `const_defined?`, `constants`: same on both. Constant reads block until the load ends on both.
  - `autoload?` blocks until the load ends and returns `nil`; CRuby returns the path at once (known, PR #9877 follow-up).
  - `const_source_location` returns the half-loaded module's location (`slow_auto.rb:1`); CRuby returns the `autoload` call site until the load finishes. Candidate D, minor.
