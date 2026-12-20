// Depends only on proto_ext, not proto_base. ext.pb.h includes base.pb.h, but
// proto_base's generated headers are not transitively visible -> must FAIL.
#include "ext.pb.h"

int leak_fn() {
  pext::Ext e;
  return e.b().v();
}
