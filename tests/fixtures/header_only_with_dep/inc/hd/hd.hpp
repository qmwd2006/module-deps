#pragma once

// Header-only module that (illegally) declares a dependency; used only to verify
// module_deps() rejects this configuration.
namespace hd {
inline int value() { return 1; }
}
