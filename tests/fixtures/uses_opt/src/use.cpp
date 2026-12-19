#include "gen/answer.hpp"

// OPT_MAGIC comes from module_deps_options(DEFINITIONS ...);
// gen/answer.hpp comes from module_deps_options(INCLUDE_DIRS ...).
int uses_opt_fn() { return OPT_MAGIC + gen::answer(); }
