#include <gtest/gtest.h>

#include "l2/l2.hpp"
#include "t3/t3.hpp"

TEST(T3Pipeline, Run) {
  EXPECT_EQ(t3::t3_run(3), "4 6 OK");
}

TEST(T3Pipeline, L2Value) {
  EXPECT_EQ(l2::l2_value(2), 5);
}
