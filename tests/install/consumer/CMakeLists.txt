cmake_minimum_required(VERSION 3.20)
project(consumer CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# Consume the installed package. Only the package name is needed; the exported
# targets are namespaced <pkg>::<target>.
find_package(module_deps_example CONFIG REQUIRED)

add_executable(consumer main.cpp)
target_link_libraries(consumer PRIVATE module_deps_example::code_tools_t2)
