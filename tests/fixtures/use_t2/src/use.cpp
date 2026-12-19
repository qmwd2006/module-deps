#include "t2/tool2.hpp"

// Direct dependency on t2 is declared by the case -> this must compile.
int fixture_use_t2() { return t2::twice_plus_one(1); }
