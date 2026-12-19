// Uses the dependency's generated protobuf header and its public API. Relies on
// proto_msg exposing its generated .pb.h and protobuf itself to consumers.
#include "msg.pb.h"
#include "proto_msg/util.hpp"

int use_proto() {
  protomod::Ping p;
  p.set_value(proto_msg::ping_value(7));
  return p.value();
}
