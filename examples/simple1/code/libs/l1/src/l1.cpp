#include "l1/l1.hpp"

#include "i1/math.hpp"  // allowed: l1 depends on i1

namespace l1 {
int l1_value(int x) { return i1::add(x, 1); }
}
