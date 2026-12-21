#ifdef DEFAULT_MACRO
#error DEFAULT_MACRO leaked into an excluded module
#endif
int excluded_value() { return 0; }
