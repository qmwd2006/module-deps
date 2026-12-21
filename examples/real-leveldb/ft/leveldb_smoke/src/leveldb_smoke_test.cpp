#include <gtest/gtest.h>
#include <leveldb/db.h>
#include <leveldb/iterator.h>
#include <leveldb/write_batch.h>

#include <filesystem>
#include <memory>
#include <string>
#include <unistd.h>

namespace {

std::filesystem::path TempPath(const char* suffix) {
  return std::filesystem::temp_directory_path() /
         ("module_deps_leveldb_ft_" + std::to_string(::getpid()) + "_" + suffix);
}

void RemoveDB(const std::filesystem::path& path) {
  std::filesystem::remove_all(path);
}

}  // namespace

TEST(LevelDB, PutGet) {
  const auto path = TempPath("putget");
  RemoveDB(path);

  leveldb::Options options;
  options.create_if_missing = true;
  leveldb::DB* db = nullptr;
  ASSERT_TRUE(leveldb::DB::Open(options, path.string(), &db).ok());

  ASSERT_TRUE(db->Put(leveldb::WriteOptions(), "key", "value").ok());
  std::string value;
  ASSERT_TRUE(db->Get(leveldb::ReadOptions(), "key", &value).ok());
  EXPECT_EQ(value, "value");

  delete db;
  RemoveDB(path);
}

TEST(LevelDB, ReopenPersists) {
  const auto path = TempPath("reopen");
  RemoveDB(path);

  leveldb::Options options;
  options.create_if_missing = true;
  {
    leveldb::DB* db = nullptr;
    ASSERT_TRUE(leveldb::DB::Open(options, path.string(), &db).ok());
    ASSERT_TRUE(db->Put(leveldb::WriteOptions(), "persist", "yes").ok());
    delete db;
  }
  {
    leveldb::DB* db = nullptr;
    ASSERT_TRUE(leveldb::DB::Open(options, path.string(), &db).ok());
    std::string value;
    ASSERT_TRUE(db->Get(leveldb::ReadOptions(), "persist", &value).ok());
    EXPECT_EQ(value, "yes");
    delete db;
  }
  RemoveDB(path);
}

TEST(LevelDB, IteratorAndWriteBatch) {
  const auto path = TempPath("batch");
  RemoveDB(path);

  leveldb::Options options;
  options.create_if_missing = true;
  leveldb::DB* raw_db = nullptr;
  ASSERT_TRUE(leveldb::DB::Open(options, path.string(), &raw_db).ok());
  std::unique_ptr<leveldb::DB> db(raw_db);

  leveldb::WriteBatch batch;
  batch.Put("a", "1");
  batch.Put("b", "2");
  ASSERT_TRUE(db->Write(leveldb::WriteOptions(), &batch).ok());

  std::unique_ptr<leveldb::Iterator> it(db->NewIterator(leveldb::ReadOptions()));
  std::string keys;
  for (it->SeekToFirst(); it->Valid(); it->Next()) {
    keys.append(it->key().ToString());
  }
  EXPECT_EQ(keys, "ab");
  EXPECT_TRUE(it->status().ok());

  std::string value;
  ASSERT_TRUE(db->Get(leveldb::ReadOptions(), "a", &value).ok());
  EXPECT_EQ(value, "1");

  RemoveDB(path);
}
