#include <benchmark/benchmark.h>
#include <leveldb/db.h>

#include <filesystem>
#include <string>
#include <unistd.h>

static void BM_LevelDB_PutGet(benchmark::State& state) {
  const auto path = std::filesystem::temp_directory_path() /
                    ("module_deps_leveldb_bench_" + std::to_string(::getpid()));
  std::filesystem::remove_all(path);

  leveldb::Options options;
  options.create_if_missing = true;
  leveldb::DB* db = nullptr;
  if (!leveldb::DB::Open(options, path.string(), &db).ok()) {
    state.SkipWithError("DB::Open failed");
    return;
  }

  std::string value;
  for (auto _ : state) {
    db->Put(leveldb::WriteOptions(), "bench-key", "bench-value");
    db->Get(leveldb::ReadOptions(), "bench-key", &value);
  }
  benchmark::DoNotOptimize(value);

  delete db;
  std::filesystem::remove_all(path);
}
BENCHMARK(BM_LevelDB_PutGet)->Unit(benchmark::kMicrosecond);

BENCHMARK_MAIN();
