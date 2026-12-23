# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).
#
# Example:
#
#   ["Action", "Comedy", "Drama", "Horror"].each do |genre_name|
#     MovieGenre.find_or_create_by!(name: genre_name)
#   end

if Rails.env.development?
  # Local test account. Log in with POST /session { login: "demo", password: "demo12345" }.
  User.find_or_create_by!(username: "demo") do |user|
    user.email = "demo@varzia.local"
    user.password = "demo12345"
    user.display_name = "Demo"
  end
end
