#include <gtest/gtest.h>
#include <leveldb/db.h>

#include <filesystem>
#include <string>
#include <unistd.h>

TEST(LevelDB, PutGet) {
  const auto path = std::filesystem::temp_directory_path() /
                    ("module_deps_leveldb_ft_" + std::to_string(::getpid()));
  std::filesystem::remove_all(path);

  leveldb::Options options;
  options.create_if_missing = true;
  leveldb::DB* db = nullptr;
  ASSERT_TRUE(leveldb::DB::Open(options, path.string(), &db).ok());

  ASSERT_TRUE(db->Put(leveldb::WriteOptions(), "key", "value").ok());
  std::string value;
  ASSERT_TRUE(db->Get(leveldb::ReadOptions(), "key", &value).ok());
  EXPECT_EQ(value, "value");

  delete db;
  std::filesystem::remove_all(path);
}
