# 覆盖率（gcov / gcovr）

```bash
./build.sh --coverage
```

等价于：

```bash
./build.sh --clean --arch <host> --variant coverage   # 构建
# 运行 code 主程序 + ft 功能测试，再生成报告
```

直接使用报告脚本：

```bash
scripts/coverage.sh                 # 构建 + 测试 + 报告
scripts/coverage.sh --no-build \
  --build-dir build/simple1/x86_64/coverage # 已有 coverage 构建时只出报告
```

依赖：

```bash
apk add gcovr          # Alpine
sudo apt install gcovr # Debian/Ubuntu
```

输出：

```text
build/simple1/<arch>/coverage/coverage/
├── coverage.txt           # 行覆盖率文本汇总
├── coverage-branches.txt  # 分支覆盖率文本汇总
├── coverage.xml           # Cobertura XML（含 line-rate / branch-rate）
└── index.html             # HTML 详情（含分支覆盖率）
```

## 覆盖范围

`--coverage` 生成**行覆盖率与分支覆盖率**。报告范围只包含 `code/`；`ft/` 测试仍会执行以覆盖 code 分支，但 ft 源码不计入报告。测试集：

- `run_b1` / `run_b2`
- `ctest -L ft`（GTest 功能测试）

这样可避免把 `install_*`、`proto_*` 等“独立子工程”也套上 gcov 链接参数（它们不是主构建的一部分，链接 target 库时需要额外的 `--coverage` 运行库）。需要全量测试请用普通 `./build.sh --clean`。

## CI

`.github/workflows/ci.yml` 的 `coverage` job 会：

1. `./build.sh --clean --coverage`
2. `scripts/coverage.sh --no-build --build-dir build/simple1/x86_64/coverage`
3. 上传 `coverage-report` artifact（`coverage.txt` / `coverage.xml` / `index.html`）
