#include <iostream>

#include "ext.pb.h"
#include "proto_ext/util.hpp"

int main() {
  std::cout << proto_ext::ext_value(6) << "\n";
  return 0;
}