// EXT_MAGIC is provided by an external target attached with module_deps_link().
// Compiles only if that link actually reaches this module.
int uses_ext_fn() { return EXT_MAGIC; }
