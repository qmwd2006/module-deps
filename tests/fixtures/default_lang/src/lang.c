#ifndef C_ONLY
#error C_ONLY missing from C compilation
#endif
#ifdef CXX_ONLY
#error CXX_ONLY leaked into C compilation
#endif
int lang_c(void) { return 0; }
