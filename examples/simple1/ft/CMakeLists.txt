# Functional tests (ft). Each subdirectory is a module_deps_ft() module with
# its own src/main.cpp (GTest bootstrap) and TEST() cases.
find_package(GTest REQUIRED)

module_deps_ft(ft/infra/i1_basic
  code/infra/i1)

module_deps_ft(ft/tools/t3_pipeline
  code/tools/t3 code/libs/l2)
