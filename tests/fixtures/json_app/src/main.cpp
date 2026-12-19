#include <nlohmann/json.hpp>

#include <iostream>

int main() {
  nlohmann::json j;
  j["hello"] = "world";
  j["n"] = 42;
  std::cout << j.dump() << "\n";
  return 0;
}
