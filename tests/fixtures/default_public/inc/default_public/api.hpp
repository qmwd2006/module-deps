#pragma once
#ifndef DEFAULT_PUBLIC_MACRO
#error DEFAULT_PUBLIC_MACRO missing from public definitions
#endif
inline int default_public_value() { return DEFAULT_PUBLIC_MACRO; }
