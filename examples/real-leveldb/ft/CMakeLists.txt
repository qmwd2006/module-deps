find_package(GTest REQUIRED)

module_deps_ft(ft/leveldb_smoke
  third_party/leveldb/api
  third_party/leveldb/db)

module_deps_ft(ft/leveldb_c_api
  third_party/leveldb/api
  third_party/leveldb/capi)

module_deps_ft(ft/leveldb_memenv
  third_party/leveldb/api
  third_party/leveldb/db
  third_party/leveldb/memenv)
