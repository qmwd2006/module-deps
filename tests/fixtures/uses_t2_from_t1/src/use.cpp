#include "t2/tool2.hpp"

// Only t1 is declared as a dependency here. t2 is a sibling of t1, not a
// dependency of this module -> this must FAIL to compile.
int fixture_bad_t2() { return t2::twice_plus_one(1); }
