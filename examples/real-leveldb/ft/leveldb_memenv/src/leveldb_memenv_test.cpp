#include <gtest/gtest.h>
#include <helpers/memenv/memenv.h>
#include <leveldb/db.h>
#include <leveldb/env.h>

#include <memory>
#include <string>

TEST(LevelDBMemEnv, PutGet) {
  std::unique_ptr<leveldb::Env> mem_env(
      leveldb::NewMemEnv(leveldb::Env::Default()));
  leveldb::Options options;
  options.create_if_missing = true;
  options.env = mem_env.get();

  leveldb::DB* raw_db = nullptr;
  ASSERT_TRUE(leveldb::DB::Open(options, "/memdb", &raw_db).ok());
  std::unique_ptr<leveldb::DB> db(raw_db);

  ASSERT_TRUE(db->Put(leveldb::WriteOptions(), "mem", "env").ok());
  std::string value;
  ASSERT_TRUE(db->Get(leveldb::ReadOptions(), "mem", &value).ok());
  EXPECT_EQ(value, "env");
}
