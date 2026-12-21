#include <gtest/gtest.h>
#include <leveldb/c.h>

#include <filesystem>
#include <string>
#include <unistd.h>

TEST(LevelDBCAPI, PutGetDelete) {
  const auto path = std::filesystem::temp_directory_path() /
                    ("module_deps_leveldb_capi_" + std::to_string(::getpid()));
  std::filesystem::remove_all(path);

  char* err = nullptr;
  leveldb_options_t* options = leveldb_options_create();
  leveldb_options_set_create_if_missing(options, 1);
  leveldb_t* db = leveldb_open(options, path.string().c_str(), &err);
  ASSERT_TRUE(err == nullptr) << (err ? err : "");
  ASSERT_NE(db, nullptr);

  leveldb_writeoptions_t* woptions = leveldb_writeoptions_create();
  leveldb_readoptions_t* roptions = leveldb_readoptions_create();

  leveldb_put(db, woptions, "key", 3, "value", 5, &err);
  ASSERT_TRUE(err == nullptr) << (err ? err : "");
  size_t value_len = 0;
  char* value = leveldb_get(db, roptions, "key", 3, &value_len, &err);
  ASSERT_TRUE(err == nullptr) << (err ? err : "");
  ASSERT_NE(value, nullptr);
  EXPECT_EQ(std::string(value, value_len), "value");
  leveldb_free(value);

  leveldb_delete(db, woptions, "key", 3, &err);
  ASSERT_TRUE(err == nullptr) << (err ? err : "");
  value = leveldb_get(db, roptions, "key", 3, &value_len, &err);
  ASSERT_TRUE(err == nullptr) << (err ? err : "");
  EXPECT_EQ(value, nullptr);

  leveldb_readoptions_destroy(roptions);
  leveldb_writeoptions_destroy(woptions);
  leveldb_close(db);
  leveldb_options_destroy(options);
  std::filesystem::remove_all(path);
}
