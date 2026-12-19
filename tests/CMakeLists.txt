# Each case is a standalone CMake project under cases/<name>. It is configured
# and built in a throwaway directory. EXPECT is one of:
#   PASS         -> configure and build must succeed
#   BUILD_FAIL   -> configure must succeed, build must fail
#   CONFIG_FAIL  -> configure must fail (invalid configuration rejected)

function(_add_case name expect)
  add_test(NAME ${name}
    COMMAND ${CMAKE_COMMAND}
      -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/cases/${name}
      -DBIN=${CMAKE_BINARY_DIR}/testcases/${name}
      -DROOT=${CMAKE_SOURCE_DIR}
      -DEXPECT=${expect}
      -P ${CMAKE_CURRENT_SOURCE_DIR}/run_case.cmake)
endfunction()

_add_case(positive_t2          PASS)
_add_case(positive_i1          PASS)
_add_case(positive_headeronly  PASS)
_add_case(positive_trailing_slash PASS)
_add_case(positive_check       PASS)
_add_case(positive_external_link PASS)
_add_case(neg_transitive_i1    BUILD_FAIL)
_add_case(neg_transitive_t1    BUILD_FAIL)
_add_case(neg_sibling_t2       BUILD_FAIL)
_add_case(neg_header_only_dep  CONFIG_FAIL)
_add_case(neg_self_dep         CONFIG_FAIL)
_add_case(neg_cycle            CONFIG_FAIL)
_add_case(neg_exe_dep          CONFIG_FAIL)
_add_case(neg_relative_bypass_check CONFIG_FAIL)
