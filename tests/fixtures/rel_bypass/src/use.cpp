// Escapes the include path via a relative path into i1's tree. i1 is only a
// transitive dependency (through t2 -> t1 -> i1), so this must be rejected by
// module_deps_check() even though the compiler would happily find the file.
#include "../../../../code/infra/i1/inc/i1/math.hpp"

int rel_bypass_fn() { return i1::add(1, 2); }
