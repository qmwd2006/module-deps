#include "log/log.hpp"

#include "i2/strings.hpp"  // allowed: log depends on i2

namespace logx {
std::string format(const std::string& s) { return i2::upper(s); }
}
