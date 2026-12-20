#include <iostream>

#include "msg.pb.h"
#include "proto_msg/util.hpp"

int main() {
  protomod::Ping p;
  p.set_value(proto_msg::ping_value(4));
  std::cout << p.value() << "\n";
  return 0;
}
