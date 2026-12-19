#include "ho/ho.hpp"

// Declared a direct dependency on the header-only module -> must compile.
int fixture_use_ho() { return ho::answer(); }
