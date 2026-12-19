#include "i1/math.hpp"

// i1 is only reachable transitively through t2 -> t1 -> i1.
// This must FAIL to compile because include visibility is not transitive.
int fixture_bad_i1() { return i1::add(1, 2); }
