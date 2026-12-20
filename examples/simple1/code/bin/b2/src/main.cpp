#include <iostream>

#include "t3/t3.hpp"    // b2 depends on t3
#include "l2/l2.hpp"    // b2 depends on l2
#include "i1/math.hpp"  // b2 depends on i1 directly

int main() {
  std::cout << t3::t3_run(5) << " " << l2::l2_value(10) << " "
            << i1::add(2, 3) << "\n";
  return 0;
}
