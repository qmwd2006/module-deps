#include <span>

int std20_value() {
  std::span<int> s;
  return static_cast<int>(s.size());
}
