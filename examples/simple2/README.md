# simple2 (independent example)

`examples/simple2` is reserved for the next standalone example.  It will have
its own `CMakeLists.txt`, `code/`, and optional `ft/`, and must be buildable
directly:

```bash
cmake -S examples/simple2 -B build/simple2
cmake --build build/simple2 -j
```

Use the reusable pieces from the repository root:

- `cmake/module_deps.cmake` and `include("../../cmake/module_deps_variant.cmake")`
- `cmake/toolchains/*`, `cmake/variants/*`
- `scripts/new_module.sh --root examples/simple2 ...`
- `./build.sh --example simple2`
