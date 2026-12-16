f = Fiber.new { exit 5 }; begin; f.resume; ensure; puts "main ensure"; end
