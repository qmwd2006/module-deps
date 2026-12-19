// i1 is only reachable transitively (t2 -> t1 -> i1). The imported t2 target
// exposes only its own include root, so this must FAIL to compile.
#include "i1/math.hpp"

int main() { return i1::add(1, 2); }
