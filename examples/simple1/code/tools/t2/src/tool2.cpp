#include "t2/tool2.hpp"

#include "t1/tool1.hpp"  // allowed: t2 declares a dependency on t1

// NOTE: t2 must NOT include "i1/math.hpp" -- it does not depend on i1 directly,
// and include dependencies are not transitive.

namespace t2 {
int twice_plus_one(int x) { return t1::twice(x) + 1; }
}
