#include "t1/tool1.hpp"

#include "i1/math.hpp"  // allowed: t1 declares a dependency on i1

namespace t1 {
int twice(int x) { return i1::add(x, x); }
}
