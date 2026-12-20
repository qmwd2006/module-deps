#include "i2/strings.hpp"

#include <cctype>

namespace i2 {
std::string upper(std::string s) {
  for (char& c : s) {
    c = static_cast<char>(std::toupper(static_cast<unsigned char>(c)));
  }
  return s;
}
}
