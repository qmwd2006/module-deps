#include <gtest/gtest.h>

#include "i1/math.hpp"

TEST(I1Basic, Add) {
  EXPECT_EQ(i1::add(2, 3), 5);
}

TEST(I1Basic, AddNegative) {
  EXPECT_EQ(i1::add(-1, 1), 0);
}
