#include "t3/t3.hpp"

#include "l1/l1.hpp"      // allowed: t3 depends on l1
#include "l2/l2.hpp"      // allowed: t3 depends on l2
#include "log/log.hpp"    // allowed: t3 depends on log

#include <string>

namespace t3 {
std::string t3_run(int x) {
  return std::to_string(l1::l1_value(x)) + " " +
         std::to_string(l2::l2_value(x)) + " " + logx::format("ok");
}
}
