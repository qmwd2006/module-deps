# Each case is a standalone CMake project under cases/<name>. It is configured
# and built in a throwaway directory. EXPECT is one of:
#   PASS         -> configure and build must succeed
#   BUILD_FAIL   -> configure must succeed, build must fail
#   CONFIG_FAIL  -> configure must fail
# MATCH, when non-empty, is a substring the failure output must contain, so a
# case cannot pass for the wrong reason.

function(_add_case name expect match)
  add_test(NAME ${name}
    COMMAND ${CMAKE_COMMAND}
      -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/cases/${name}
      -DBIN=${CMAKE_BINARY_DIR}/testcases/${name}
      -DROOT=${CMAKE_SOURCE_DIR}
      -DEXPECT=${expect}
      "-DMATCH=${match}"
      -P ${CMAKE_CURRENT_SOURCE_DIR}/run_case.cmake)
endfunction()

_add_case(positive_t2                PASS "")
_add_case(positive_i1                PASS "")
_add_case(positive_headeronly        PASS "")
_add_case(positive_trailing_slash    PASS "")
_add_case(positive_check             PASS "")
_add_case(positive_check_strict      PASS "")
_add_case(positive_external_link     PASS "")
_add_case(positive_module_options    PASS "")
_add_case(layer_ok                   PASS "")
_add_case(gtest_case                 PASS "")
_add_case(bench_case                 PASS "")
_add_case(c_module                   PASS "")
_add_case(std_standard               PASS "")
_add_case(arch_sources               PASS "")
_add_case(external_public            PASS "")
_add_case(shared                     PASS "")
_add_case(protobuf                   PASS "")
_add_case(protobuf_import            PASS "")

add_test(NAME protobuf_import_run
  COMMAND ${CMAKE_BINARY_DIR}/testcases/protobuf_import/tests_fixtures_proto_ext_app)
set_tests_properties(protobuf_import_run PROPERTIES
  DEPENDS protobuf_import
  PASS_REGULAR_EXPRESSION "7")
_add_case(json                       PASS "")
_add_case(default_options            PASS "")
_add_case(default_options_exclude    PASS "")
_add_case(default_options_interface  PASS "")
_add_case(default_options_public     PASS "")
_add_case(default_options_link       PASS "")
_add_case(default_options_order      CONFIG_FAIL "before any module_deps")
_add_case(default_options_language   PASS "")
_add_case(module_options_language    PASS "")
_add_case(private_include           PASS "")
_add_case(private_include_leak      BUILD_FAIL "No such file")
_add_case(internal_include          PASS "")
_add_case(internal_transitive       BUILD_FAIL "No such file")
_add_case(generated_include         PASS "")
_add_case(generated_public          PASS "")

# json: the executable built by the case must run and produce real JSON.
add_test(NAME json_run
  COMMAND ${CMAKE_BINARY_DIR}/testcases/json/tests_fixtures_json_app)
set_tests_properties(json_run PROPERTIES
  DEPENDS json
  PASS_REGULAR_EXPRESSION [["hello":"world"]])

add_test(NAME shared_run
  COMMAND ${CMAKE_BINARY_DIR}/testcases/shared/code_bin_b1)
set_tests_properties(shared_run PROPERTIES
  DEPENDS shared
  PASS_REGULAR_EXPRESSION "10 11")

add_test(NAME gtest_run
  COMMAND ${CMAKE_BINARY_DIR}/testcases/gtest_case/tests_fixtures_gtest_mod_test)
set_tests_properties(gtest_run PROPERTIES
  DEPENDS gtest_case
  PASS_REGULAR_EXPRESSION "PASSED")

_add_case(external_private_fail    BUILD_FAIL "No such file")
_add_case(neg_transitive_i1          BUILD_FAIL "No such file")
_add_case(neg_transitive_t1          BUILD_FAIL "No such file")
_add_case(neg_sibling_t2             BUILD_FAIL "No such file")
_add_case(neg_header_only_dep        CONFIG_FAIL "cannot declare")
_add_case(neg_self_dep               CONFIG_FAIL "depends on itself")
_add_case(neg_cycle                  CONFIG_FAIL "dependency cycle detected")
_add_case(neg_exe_dep                CONFIG_FAIL "is an executable")
_add_case(neg_relative_bypass_check  CONFIG_FAIL "not a declared dependency")
_add_case(neg_public_header_leak     CONFIG_FAIL "public headers must be self-contained")
_add_case(name_collision            PASS "")
_add_case(neg_options_headeronly     CONFIG_FAIL "header-only module")
_add_case(neg_options_include_dirs   CONFIG_FAIL "INCLUDE_DIRS is not allowed")
_add_case(neg_public_includes_private CONFIG_FAIL "private header")
_add_case(neg_auto_check             CONFIG_FAIL "not a declared dependency")
_add_case(neg_c_language             CONFIG_FAIL "has C sources")
_add_case(neg_proto_import_transitive BUILD_FAIL "No such file")
_add_case(neg_layer                  CONFIG_FAIL "layer violation")

add_test(NAME linkopts
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/cases/linkopts
    -DBIN=${CMAKE_BINARY_DIR}/testcases/linkopts
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/linkopts_test.cmake)

add_test(NAME install_export
  COMMAND ${CMAKE_COMMAND}
    -DBUILD_DIR=${CMAKE_BINARY_DIR}
    -DPREFIX=${CMAKE_BINARY_DIR}/install-prefix
    -DCONSUMER_SRC=${CMAKE_CURRENT_SOURCE_DIR}/install/consumer
    -DCONSUMER_BIN=${CMAKE_BINARY_DIR}/install-consumer-build
    -P ${CMAKE_CURRENT_SOURCE_DIR}/install_test.cmake)

add_test(NAME graph_export
  COMMAND ${CMAKE_COMMAND}
    -DGRAPH=${CMAKE_BINARY_DIR}/module-deps-graph.json
    -DDOT=${CMAKE_BINARY_DIR}/module-deps-graph.dot
    -DMERMAID=${CMAKE_BINARY_DIR}/module-deps-graph.mmd
    -P ${CMAKE_CURRENT_SOURCE_DIR}/check_graph.cmake)

add_test(NAME includes_export
  COMMAND ${CMAKE_COMMAND}
    -DFILE=${CMAKE_BINARY_DIR}/module-includes.json
    -DGRAPH=${CMAKE_BINARY_DIR}/module-deps-graph.json
    -P ${CMAKE_CURRENT_SOURCE_DIR}/check_includes.cmake)

add_test(NAME external_dep_install
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/external_install
    -DBUILD_DIR=${CMAKE_BINARY_DIR}/external-project-build
    -DPREFIX=${CMAKE_BINARY_DIR}/external-prefix
    -DCONSUMER_SRC=${CMAKE_CURRENT_SOURCE_DIR}/external_install/consumer
    -DCONSUMER_BIN=${CMAKE_BINARY_DIR}/external-consumer-build
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/external_install_test.cmake)

add_test(NAME proto_install
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/proto_install
    -DBUILD_DIR=${CMAKE_BINARY_DIR}/proto-project-build
    -DPREFIX=${CMAKE_BINARY_DIR}/proto-prefix
    -DCONSUMER_SRC=${CMAKE_CURRENT_SOURCE_DIR}/proto_install/consumer
    -DCONSUMER_BIN=${CMAKE_BINARY_DIR}/proto-consumer-build
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/proto_install_test.cmake)

add_test(NAME linkdirs_install
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/linkdirs_install
    -DBUILD_DIR=${CMAKE_BINARY_DIR}/linkdirs-project-build
    -DPREFIX=${CMAKE_BINARY_DIR}/linkdirs-prefix
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/linkdirs_install_test.cmake)

add_test(NAME proto_import_install
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/proto_import_install
    -DBUILD_DIR=${CMAKE_BINARY_DIR}/proto-import-project-build
    -DPREFIX=${CMAKE_BINARY_DIR}/proto-import-prefix
    -DCONSUMER_SRC=${CMAKE_CURRENT_SOURCE_DIR}/proto_import_install/consumer
    -DCONSUMER_BIN=${CMAKE_BINARY_DIR}/proto-import-consumer-build
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/proto_import_install_test.cmake)

add_test(NAME shared_install
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/shared_install
    -DBUILD_DIR=${CMAKE_BINARY_DIR}/shared-project-build
    -DPREFIX=${CMAKE_BINARY_DIR}/shared-prefix
    -DCONSUMER_SRC=${CMAKE_CURRENT_SOURCE_DIR}/shared_install/consumer
    -DCONSUMER_BIN=${CMAKE_BINARY_DIR}/shared-consumer-build
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/shared_install_test.cmake)

add_test(NAME monorepo
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/monorepo
    -DBUILD_DIR=${CMAKE_BINARY_DIR}/monorepo-build
    -DPREFIX=${CMAKE_BINARY_DIR}/monorepo-prefix
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/monorepo_test.cmake)

add_test(NAME unit_helpers
  COMMAND ${CMAKE_COMMAND} -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/unit_helpers.cmake)

add_test(NAME scan_cache
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/cases/positive_check
    -DBIN=${CMAKE_BINARY_DIR}/scan-cache-build
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/scan_cache_test.cmake)

add_test(NAME scan_cache_prune
  COMMAND ${CMAKE_COMMAND}
    -DBIN=${CMAKE_BINARY_DIR}/scan-cache-prune
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/scan_cache_prune_test.cmake)

add_test(NAME computed_include
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/cases/computed_include
    -DBIN=${CMAKE_BINARY_DIR}/computed-include-build
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/computed_include_test.cmake)

add_test(NAME unity_build
  COMMAND ${CMAKE_COMMAND}
    -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/cases/unity_build
    -DBIN=${CMAKE_BINARY_DIR}/unity-build
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/unity_test.cmake)

add_test(NAME new_module_script
  COMMAND ${CMAKE_COMMAND}
    -DBIN=${CMAKE_BINARY_DIR}/new-module-test
    -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/new_module_test.cmake)

add_test(NAME json_vendored
  COMMAND ${CMAKE_COMMAND} -DROOT=${CMAKE_SOURCE_DIR}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/json_vendored_test.cmake)

add_test(NAME eclipse_project
  COMMAND ${CMAKE_COMMAND}
    -DROOT=${CMAKE_SOURCE_DIR}
    -DSOURCE_DIR=${CMAKE_SOURCE_DIR}/examples/${MODULE_DEPS_EXAMPLE}
    -DBUILD_DIR=${CMAKE_BINARY_DIR}
    -DBIN=${CMAKE_BINARY_DIR}/testcases/eclipse-project
    -DNAME=${MODULE_DEPS_EXAMPLE}
    -DCXX=${CMAKE_CXX_COMPILER}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/eclipse_project_test.cmake)

add_test(NAME eclipse_project_descendant
  COMMAND ${CMAKE_COMMAND}
    -DROOT=${CMAKE_SOURCE_DIR}
    -DSOURCE_DIR=${CMAKE_SOURCE_DIR}/examples/${MODULE_DEPS_EXAMPLE}
    -DBUILD_DIR=${CMAKE_BINARY_DIR}
    -DBIN=${CMAKE_BINARY_DIR}/testcases/eclipse-project-descendant
    -DNAME=${MODULE_DEPS_EXAMPLE}
    -DCXX=${CMAKE_CXX_COMPILER}
    -P ${CMAKE_CURRENT_SOURCE_DIR}/eclipse_project_descendant_test.cmake)
