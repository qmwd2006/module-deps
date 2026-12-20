#include "ext.pb.h"
#include "proto_ext/util.hpp"

namespace proto_ext {
int ext_value(int v) {
  pext::Ext e;
  e.mutable_b()->set_v(v);
  return e.b().v();
}
}
