Fiber.new { at_exit { puts "registered from fiber" } }.resume; exit 0
