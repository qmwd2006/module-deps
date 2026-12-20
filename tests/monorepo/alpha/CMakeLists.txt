module_deps_namespace(alpha ROOT "${MODULE_DEPS_REPO_ROOT}/tests/monorepo/alpha/srcroot")

module_deps(util)
module_deps(app util)

module_deps_check(STRICT_PUBLIC_HEADERS)
module_deps_export_graph("${CMAKE_BINARY_DIR}/alpha-graph.json" NAMESPACE alpha)
module_deps_install(PACKAGE alpha_pkg NAMESPACE alpha)
