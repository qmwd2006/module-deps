#ifndef CXX_ONLY
#error CXX_ONLY missing from C++ compilation
#endif
#ifdef C_ONLY
#error C_ONLY leaked into C++ compilation
#endif
int lang_cpp() { return 0; }
