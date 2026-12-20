#include "l2/l2.hpp"

#include "l1/l1.hpp"    // allowed: l2 depends on l1
#include "i1/math.hpp"  // allowed: l2 also depends on i1 directly

namespace l2 {
// Diamond on i1: l2 reaches i1 both directly and through l1.
int l2_value(int x) { return i1::add(l1::l1_value(x), 2); }
}
