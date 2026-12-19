# Each case is a standalone CMake project under cases/<name>. It is configured
# and built in a throwaway directory; positive cases must build, negative cases
# must fail to build (proving the forbidden header is invisible).

function(_add_case name expect_fail)
  add_test(NAME ${name}
    COMMAND ${CMAKE_COMMAND}
      -DSRC=${CMAKE_CURRENT_SOURCE_DIR}/cases/${name}
      -DBIN=${CMAKE_BINARY_DIR}/testcases/${name}
      -DROOT=${CMAKE_SOURCE_DIR}
      -DEXPECT_FAIL=${expect_fail}
      -P ${CMAKE_CURRENT_SOURCE_DIR}/run_case.cmake)
endfunction()

_add_case(positive_t2     OFF)
_add_case(positive_i1     OFF)
_add_case(neg_transitive_i1 ON)
_add_case(neg_sibling_t2    ON)
