# File operations from threads

No model. `file_stress.rb`, 8 threads, 30 rounds: `File::EXCL` (exactly one creator), `flock(LOCK_EX)` counter with separate `File` objects, `LOCK_NB` holders never overlap, `Tempfile.create` and `Dir.mktmpdir` names unique, `FileUtils.mkdir_p` on one path, `File.rename` of one source. Nothing found on either Ruby.
