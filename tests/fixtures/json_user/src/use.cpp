#include <nlohmann/json.hpp>

#include <string>

// Round-trip through the single-header JSON library.
std::string json_roundtrip(const std::string& text) {
  auto j = nlohmann::json::parse(text);
  return j.dump();
}
