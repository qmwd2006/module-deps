#include <benchmark/benchmark.h>

static void BM_Tiny(benchmark::State& s) {
  for (auto _ : s) {
    (void)_;
  }
}
BENCHMARK(BM_Tiny);
BENCHMARK_MAIN();