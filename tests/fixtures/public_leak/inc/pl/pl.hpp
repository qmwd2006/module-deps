#pragma once

// Leaky public header: includes a dependency's header, forcing every consumer of
// this module to also depend on i1. Must be rejected by
// module_deps_check(STRICT_PUBLIC_HEADERS).
#include "i1/math.hpp"

namespace pl {
inline int v() { return i1::add(1, 2); }
}
