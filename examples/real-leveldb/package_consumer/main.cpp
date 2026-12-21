#include <leveldb/db.h>

#include <filesystem>
#include <iostream>
#include <string>

int main() {
  const auto path = std::filesystem::temp_directory_path() /
                    "module_deps_real_leveldb_consumer";
  std::filesystem::remove_all(path);

  leveldb::Options options;
  options.create_if_missing = true;
  leveldb::DB* db = nullptr;
  auto status = leveldb::DB::Open(options, path.string(), &db);
  if (!status.ok()) {
    std::cerr << status.ToString() << "\n";
    return 1;
  }
  db->Put(leveldb::WriteOptions(), "answer", "42");
  std::string value;
  status = db->Get(leveldb::ReadOptions(), "answer", &value);
  delete db;
  std::filesystem::remove_all(path);
  if (!status.ok() || value != "42") {
    return 1;
  }
  std::cout << "real-leveldb consumer ok\n";
  return 0;
}
