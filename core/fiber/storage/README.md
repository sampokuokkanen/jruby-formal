# Fiber storage

No model. `probe.rb`: 23 cases of `Fiber[]`/`Fiber[]=`/`storage`/`storage=` and `Fiber.new(storage:)`: inheritance into child fibers, threads and threads started inside fibers, isolation of writes, `storage: true`/`nil`/hash, key type checks, frozen hash, access from another fiber, `Enumerator#next`. Output identical on CRuby 4.0.10 and JRuby. Nothing found.
