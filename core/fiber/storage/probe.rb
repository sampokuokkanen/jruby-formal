# Fiber storage (Fiber[] / Fiber.current.storage) inheritance and isolation.
def c(label) = puts("#{label}: #{(begin; yield; rescue Exception => e; "#{e.class}: #{e.message[0, 70]}"; end).inspect}")
Fiber[:a] = 1
c("child fiber inherits") { Fiber.new { Fiber[:a] }.resume }
c("child write isolated") { Fiber.new { Fiber[:a] = 2 }.resume; Fiber[:a] }
c("thread inherits copy") { Thread.new { Fiber[:a] }.value }
c("thread write isolated") { Thread.new { Fiber[:a] = 3 }.join; Fiber[:a] }
c("storage: true shares") { Fiber.new(storage: true) { Fiber[:a] = 4 }.resume; Fiber[:a] }
c("storage: nil empty") { Fiber.new(storage: nil) { Fiber[:a] }.resume }
c("storage: hash") { Fiber.new(storage: {b: 5}) { [Fiber[:a], Fiber[:b]] }.resume }
c("storage: hash string key") { Fiber.new(storage: {"s" => 1}) {}.resume }
c("Fiber[] string key") { Fiber["x"] }
c("Fiber[]= string key") { Fiber["x"] = 1 }
c("storage getter copy") { s = Fiber.current.storage; s[:z] = 9; Fiber[:z] }
c("storage= replaces") { Fiber.new { Fiber.current.storage = {q: 1}; [Fiber[:q], Fiber[:a]] }.resume }
c("storage of other fiber") { f = Fiber.new { Fiber.yield }; f.resume; f.storage }
c("storage= other fiber") { f = Fiber.new { Fiber.yield }; f.resume; f.storage = {} }
c("Fiber[]= nil deletes") { Fiber.new { Fiber[:a] = nil; Fiber.current.storage }.resume }
c("Enumerator#next sees storage") { Fiber[:e] = :en; [1].each.then { |e| Enumerator.new { |y| y << Fiber[:e] } }.next }
c("lazy storage after Fiber.new") { f = Fiber.new { Fiber[:late] }; Fiber[:late] = :set_after_new; f.resume }
c("thread created in fiber inherits fiber storage") { Fiber.new(storage: {tf: 1}) { Thread.new { Fiber[:tf] }.value }.resume }
c("storage: true then thread") { Fiber.new(storage: true) { Thread.new { Fiber[:a] = 77 }.join; Fiber[:a] }.resume }
c("storage frozen hash") { Fiber.new(storage: {k: 1}.freeze) { Fiber[:k] = 2; Fiber[:k] }.resume }
c("storage non-symbol key") { Fiber.new(storage: {1 => 2}) {}.resume }
c("Fiber[] with Integer") { Fiber[1] }
c("storage.equal? across calls") { Fiber.current.storage.equal?(Fiber.current.storage) }
