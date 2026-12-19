#include <iostream>

// Only the installed headers of the directly-linked module are used. t2 pulls
// its internal deps (t1 -> i1) through the exported LINK_ONLY interface.
#include "t2/tool2.hpp"

int main() {
  std::cout << t2::twice_plus_one(5) << "\n";  // t1::twice(5) + 1 = 11
  return 0;
}
