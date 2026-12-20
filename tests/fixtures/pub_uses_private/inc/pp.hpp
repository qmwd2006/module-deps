#pragma once

// Public header that illegally includes a private header from this module's
// own src/. Consumers would not have src/, so this must be rejected in strict
// mode.
#include "../src/detail.hpp"

namespace pp {
inline int get() { return detail_value(); }
}
