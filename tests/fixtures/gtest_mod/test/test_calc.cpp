#include <gtest/gtest.h>

#include "gtest_mod/calc.hpp"

TEST(GModAdd, Basic) { EXPECT_EQ(gmod::add(2, 3), 5); }