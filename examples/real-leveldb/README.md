# real-leveldb (P2)

真实第三方库示例：Google LevelDB，拆成多个 module_deps 模块。

## 模块

```text
third_party/leveldb/api        # 唯一公共 API：include/leveldb（header-only）
third_party/leveldb/port       # internal 头 + 生成 port_config.h（GENERATED_INCLUDE）
third_party/leveldb/util       # internal 头 -> api, port（INTERNAL_INCLUDE）
third_party/leveldb/table      # internal 头 -> api, port, util（INTERNAL_INCLUDE）
third_party/leveldb/db         # private 头 -> api, port, util, table（PRIVATE_INCLUDE）
third_party/leveldb/capi       # C API (db/c.cc) -> api, db
third_party/leveldb/memenv     # memenv private 头 -> api, port, util
third_party/leveldb/tools      # leveldbutil 可执行 -> api, db
code/app                       # -> api, db
ft/leveldb_smoke               # -> api, db
```

层序：`api → port → util → table → db → capi/memenv/tools → app → ft`。

## P2 结构

- 仅 Linux POSIX；
- `port/port_config.h` 由 `configure_file` 生成，通过 `GENERATED_INCLUDE` 暴露给直接依赖；
- `util`/`table` 的内部头在 `internal/`，用 `INTERNAL_INCLUDE` 只给直接依赖；
- `db`/`memenv` 的内部头在 `private/`，用 `PRIVATE_INCLUDE` 仅本模块可见；
- `module_deps_check(STRICT_PUBLIC_HEADERS)` 已开启；`api/inc` 是唯一公共头集合。

验证结果：`code_app` 只拿到 `api/inc` 的 include 路径；`db/db_impl.h` 等内部头不会出现在 app 的编译命令行。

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

`ft/leveldb_smoke` 验证 Put/Get round-trip。
