#include "i1/math.hpp"

// i1 is declared as a direct dependency -> this must compile.
int fixture_use_i1() { return i1::add(1, 2); }
