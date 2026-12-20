#include "base.pb.h"
#include "ext.pb.h"
#include "proto_ext/util.hpp"

int user_fn() {
  pbase::Base b;
  b.set_v(proto_ext::ext_value(8));
  return b.v();
}
