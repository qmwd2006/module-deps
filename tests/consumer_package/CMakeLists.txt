cmake_minimum_required(VERSION 3.20)
project(consumer_package VERSION 1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Consume only the installed package (no repo source paths).
find_package(module_deps 1.2 CONFIG REQUIRED)
list(APPEND CMAKE_MODULE_PATH "${MODULE_DEPS_CMAKE_DIR}")
include(module_deps)

module_deps(code/hello)
module_deps(code/app code/hello)

enable_testing()
add_test(NAME consumer_run COMMAND code_app)
set_tests_properties(consumer_run PROPERTIES PASS_REGULAR_EXPRESSION "42")
