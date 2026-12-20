#include <iostream>

#include "t1/tool1.hpp"  // allowed: b1 depends on t1
#include "t2/tool2.hpp"  // allowed: b1 depends on t2

// NOTE: b1 must NOT include "i1/math.hpp" even though t1/t2 (transitively) use
// it: include visibility does not chain.

int main() {
  std::cout << t1::twice(5) << " " << t2::twice_plus_one(5) << "\n";
  return 0;
}
