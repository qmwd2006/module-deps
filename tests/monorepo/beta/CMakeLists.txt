module_deps_namespace(beta ROOT "${MODULE_DEPS_REPO_ROOT}/tests/monorepo/beta/srcroot")

module_deps(util)
module_deps(app util)

module_deps_check(STRICT_PUBLIC_HEADERS)
module_deps_export_graph("${CMAKE_BINARY_DIR}/beta-graph.json" NAMESPACE beta)
module_deps_install(PACKAGE beta_pkg NAMESPACE beta)
