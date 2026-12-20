# real-leveldb (P1)

真实第三方库示例：Google LevelDB，拆成多个 module_deps 模块。

## 模块

```text
third_party/leveldb/api        # include/leveldb 公共头（header-only）
third_party/leveldb/port       # port.h / port_stdcxx.h / port_config.h
third_party/leveldb/util       # -> api, port
third_party/leveldb/table      # -> api, port, util
third_party/leveldb/db         # -> api, port, util, table
third_party/leveldb/capi       # C API (db/c.cc) -> api, db
third_party/leveldb/memenv     # memenv -> api, port, util
third_party/leveldb/tools      # leveldbutil 可执行 -> api, db
code/app                       # -> api, db
ft/leveldb_smoke               # -> api, db
```

层序：`api → port → util → table → db → capi/memenv/tools → app → ft`。

## P1 约束

- 仅 Linux POSIX；
- `port/port_config.h` 预先按 Linux 生成（无 crc32c/snappy/zstd）；
- 内部头目前放在各模块 `inc/`，因此 `module_deps_check()` 使用**非严格**模式；
- 后续 P2 应增加私有 include / 生成 include，再把内部头移出公共 inc 并开启 strict。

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
