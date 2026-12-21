# real-leveldb (P4)

真实第三方库示例：Google LevelDB，拆成多个 module_deps 模块。

## 模块

```text
third_party/leveldb/api        # 唯一公共 API：include/leveldb（header-only）
third_party/leveldb/port       # internal 头 + 生成 port_config.h（GENERATED_INCLUDE）
third_party/leveldb/util       # internal 头 -> api, port（INTERNAL_INCLUDE）
third_party/leveldb/table      # internal 头 -> api, port, util（INTERNAL_INCLUDE）
third_party/leveldb/db         # private 头 -> api, port, util, table（PRIVATE_INCLUDE）
third_party/leveldb/capi       # C API (db/c.cc) -> api, db
third_party/leveldb/memenv     # internal 头 -> api, port, util（ft 直接使用）
third_party/leveldb/tools      # leveldbutil 可执行 -> api, db
code/app                       # -> api, db
ft/leveldb_smoke               # -> api, db（Put/Get、重开、迭代器、WriteBatch）
ft/leveldb_c_api               # -> api, capi（C API 读写/删除）
ft/leveldb_memenv              # -> api, db, memenv（内存 Env）
bench/leveldb                  # 可选 Google Benchmark（MODULE_DEPS_BUILD_BENCH=ON）
package_consumer               # find_package(real_leveldb) 消费方
```

层序：`api → port → util → table → db → capi/memenv/tools → app → ft`。

## P4 工程化

- 仅 Linux POSIX；
- `port/port_config.h` 由 `configure_file` 生成，通过 `GENERATED_INCLUDE` 暴露给直接依赖；
- `port`/`util`/`table`/`memenv` 的内部头在 `internal/`，用 `INTERNAL_INCLUDE` 只给直接依赖；
- `db` 的内部头在 `private/`，用 `PRIVATE_INCLUDE` 仅本模块可见；
- `module_deps_check(STRICT_PUBLIC_HEADERS)` 已开启；`api/inc` 是唯一公共头集合；
- `leveldbutil` 可执行、C API、memenv、功能测试和安装包消费方均已启用；
- 增加 CMakePresets（native/debug/x86_64/aarch64）；
- 增加 `bench/leveldb` Google Benchmark（`MODULE_DEPS_BUILD_BENCH=ON`）；
- `scripts/coverage.sh` 支持 LevelDB 源码过滤与自定义测试正则，CI 生成覆盖率报告。

验证结果：`code_app` 只拿到 `api/inc` 的 include 路径；`db/db_impl.h` 等内部头不会出现在 app 的编译命令行。原生测试共 7 个（app、tools usage、5 个 GTest）；aarch64 交叉构建、benchmark 和 coverage 在 CI 中验证。

## 构建

```bash
cmake -S examples/real-leveldb -B build/real-leveldb
cmake --build build/real-leveldb -j
ctest --test-dir build/real-leveldb --output-on-failure
```

或：

```bash
./build.sh --clean --example real-leveldb
```

## 运行

`build/real-leveldb/code_app` 打开临时 LevelDB，Put/Get `hello=world`，输出 `leveldb ok`。

功能测试：`leveldb_smoke`（Put/Get、重开、迭代器、WriteBatch）、`leveldb_c_api`（C API Put/Get/Delete）、`leveldb_memenv`（内存 Env）。

## Benchmark / Coverage / Presets

```bash
# 可选 benchmark
cmake -S examples/real-leveldb -B build/real-leveldb-bench -DMODULE_DEPS_BUILD_BENCH=ON
cmake --build build/real-leveldb-bench -j
ctest --test-dir build/real-leveldb-bench -R leveldb_bench_smoke --output-on-failure

# presets
cd examples/real-leveldb
cmake --preset default
cmake --build --preset default -j
ctest --preset default

# 覆盖率（生成 coverage/coverage.txt、coverage.xml、index.html）
./build.sh --coverage --example real-leveldb

# Eclipse 工程（CI 还会用真实 Eclipse headless 导入并校验索引）
./build.sh --clean --no-test --example real-leveldb \
  --eclipse --eclipse-dir /tmp/eclipse-real-leveldb
scripts/verify_eclipse_headless.sh \
  --eclipse-home /path/to/eclipse-cpp \
  --project-dir /tmp/eclipse-real-leveldb \
  --workspace /tmp/eclipse-ws-real-leveldb \
  --name real-leveldb --build --require-index --clean-workspace
```
