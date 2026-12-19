#include "t1/tool1.hpp"

// Only t2 is declared as a dependency here. t1 is a private dependency of t2,
// so it is NOT transitively visible -> this must FAIL to compile.
int fixture_bad_t1() { return t1::twice(2); }
