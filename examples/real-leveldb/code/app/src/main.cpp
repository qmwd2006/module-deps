#include <leveldb/db.h>

#include <filesystem>
#include <iostream>
#include <string>
#include <unistd.h>

int main() {
  const auto path = std::filesystem::temp_directory_path() /
                    ("module_deps_leveldb_" + std::to_string(::getpid()));
  std::filesystem::remove_all(path);

  leveldb::Options options;
  options.create_if_missing = true;
  leveldb::DB* db = nullptr;
  leveldb::Status status = leveldb::DB::Open(options, path.string(), &db);
  if (!status.ok()) {
    std::cerr << status.ToString() << "\n";
    return 1;
  }

  status = db->Put(leveldb::WriteOptions(), "hello", "world");
  std::string value;
  if (status.ok()) {
    status = db->Get(leveldb::ReadOptions(), "hello", &value);
  }
  delete db;
  std::filesystem::remove_all(path);

  if (!status.ok() || value != "world") {
    std::cerr << status.ToString() << "\n";
    return 1;
  }
  std::cout << "leveldb ok\n";
  return 0;
}
