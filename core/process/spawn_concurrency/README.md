# Process creation from threads

No model.

- `spawn_stress.rb`: 8 threads x 10 rounds each run `IO.popen`, `Open3.capture2`, backticks and `Process.spawn` + `wait2`; output and exit status reach the right thread. A pipe opened in one thread is not inherited by a child spawned in another. `$?` is per thread. Nothing found.
- `chdir_threads.rb`: `Dir.chdir` while another thread is in a `chdir` block raises `conflicting chdir during another chdir block` on both.
