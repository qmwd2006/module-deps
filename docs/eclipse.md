# Eclipse CDT 工程生成

CMake 自带的 `Eclipse CDT4` 生成器以 build 目录为工程根，且对 target 级 include / `$<BUILD_INTERFACE:...>` 支持不完整，浏览和 F3 跳转都不理想。本仓库改为：

1. CMake 只产出 `compile_commands.json`（顶层已强制 `CMAKE_EXPORT_COMPILE_COMMANDS=ON`）；
2. `scripts/gen_eclipse.cmake` 解析真实编译参数，生成 `.project` / `.cproject`；
3. 工程用 linked resources 镜像源码树，include/define 与构建完全一致。

## 使用

```bash
# 生成到默认目录 <repo>/.eclipse（已 gitignore）
./build.sh --eclipse

# 指定工程文件目录
./build.sh --eclipse --eclipse-dir /path/to/eclipse-project
```

`--eclipse` 会先正常 configure/build（确保 protobuf 等生成头已存在），再生成工程。也可单独重生成：

```bash
cmake -DSOURCE_DIR="$PWD" -DBUILD_DIR="$PWD/build" \
      -DPROJECT_DIR="$PWD/.eclipse" -DSOURCE_DIR="$PWD/examples/simple1" -DNAME=simple1 \
      -P scripts/gen_eclipse.cmake
```

或使用 preset：

```bash
cmake --preset eclipse && cmake --build --preset eclipse -j
```

## 生成内容

```text
.eclipse/
  .project          # linked resources + 外部 builder
  .cproject         # source entries / include paths / defines / scanner
  .settings/
    org.eclipse.cdt.core.prefs
```

工程内目录以工程所在目录为根：

- 默认源根是 `examples/simple1`：每个顶层目录/文件生成 linked resource（`code/`、`ft/`、`CMakeLists.txt`）；
- 若 `--eclipse-dir` 指向示例源码根，不建 linked resource，工程根就是示例根；
- 若指向源码树外，使用绝对路径 link，层级仍镜像但不可整体搬移。

include/define 来自 `compile_commands.json`，包括：

- 每个模块的 `inc/`；
- protobuf 生成目录（build 下 gen 路径）；
- 编译器内置 include 与宏（脚本调用 `c++ -E -v` / `-dM -E` 采集）；
- 各模块的 `-D` 与 `-std`。

## 导入 Eclipse

1. File → Import → General → Existing Projects into Workspace；
2. Select root directory 选 `.eclipse`（或你指定的工程目录）；
3. Finish。

导入后：

- Project Explorer 根下是 `code/`、`tests/`、`cmake/` 等，与源码树一致；
- 在 `code/bin/b1/src/main.cpp` 中对 `#include "i1/math.hpp"` 按 F3，应打开 `examples/simple1/code/infra/i1/inc/i1/math.hpp`；
- 对符号按 F3 在声明/定义间跳转；
- 首次导入后让索引跑完（右下角进度）；如未索引，右键工程 → Index → Rebuild。

## 构建

生成的 `.project` 配置了一个外部 builder（默认 `cmake --build build -j`）。在 Eclipse 内直接 Build 可用；也可以继续用终端 `./build.sh`。索引不依赖 Eclipse 构建。

## 重新生成

CMake 结构、模块依赖、编译选项变化后重新执行：

```bash
./build.sh --eclipse
```

生成器只覆盖带 `module_deps_eclipse` 标记的 `.project`/`.cproject`；若目录中已有用户自己的工程文件，会拒绝覆盖（脚本调用可加 `-DFORCE=1`）。

## 限制

- **单配置、union 语义**：`.cproject` 是工程级 include/define 并集；若不同 target 对同名头有不同 include 顺序，F3 可能选错。后续可加 per-module 工程模式。
- **生成头需先构建**：`protobuf` 的 `.pb.h` 在 build 后才存在；`--eclipse` 已先 build。只生成未 build 时，索引会暂时找不到生成头。
- **根模式无资源过滤**：`--eclipse-dir .` 时 `build/` 会出现在工程树中，可自行在工程属性里加 Resource Filter。
- **不提交工程文件**：`.eclipse/`、`.project`、`.cproject`、`.settings/` 均已加入 `.gitignore`。

## 自动验证

`tests/eclipse_project_test.cmake` 会生成工程并运行 `tests/check_eclipse_project.py`：

- **V1 结构**：linked resources 与源码顶层目录一致、类型正确；`kind="src"` 与目录集合一致；include 路径存在；无重复 link/macro；必要 nature/builder 存在。
- **V2 参数保真**：`compile_commands.json` 中每个 `-I/-isystem/-iquote` 都出现在 `.cproject`；每个 `-D` 的名称/值一致；每个被编译源文件都被 source entry 覆盖。

Eclipse 真正导入/索引/F3 属于 V3/V4：V3 在独立 CI job 中执行（见下），V4 需人工或 nightly。

## V3：GitHub Actions 无头验证

`.github/workflows/ci.yml` 的 `eclipse-headless` job 会：

1. 安装 JDK 21，下载固定版本 **Eclipse IDE for C/C++ Developers 2025-12 R**（`actions/cache` 缓存 ~400MB）；
2. `./build.sh --clean --no-test --eclipse` 生成工程；
3. 运行 `scripts/verify_eclipse_headless.sh`：
   - `org.eclipse.cdt.managedbuilder.core.headlessbuild -import` 导入工程；
   - 断言 workspace 中生成项目元数据；
   - 尝试 `-build`：若因 Makefile/外部 builder 项目不受 managed build 支持而失败，记录 warning（import 仍算通过）；真实构建错误则失败；
4. 失败时上传 `eclipse-ws` 日志。

本地可直接：

```bash
scripts/verify_eclipse_headless.sh \
  --eclipse-home /path/to/eclipse \
  --project-dir .eclipse \
  --workspace /tmp/eclipse-ws \
  --name module-deps --build
```

注意：V3 验证的是 **Eclipse 能加载生成的 `.project/.cproject`**；索引/F3 仍属 V4，建议人工或 nightly 用 Xvfb/SWTBot。

## 排错

| 现象 | 处理 |
|---|---|
| `compile_commands.json not found` | 用 `./build.sh --eclipse`，或配置时加 `-DCMAKE_EXPORT_COMPILE_COMMANDS=ON` |
| F3 跳到 build 下的副本 | 不要用 CMake 自带 Eclipse 生成器；确认使用本脚本生成并导入 `.eclipse` |
| 生成头无法解析 | 先完整构建一次，再重新生成工程并 Rebuild Index |
| 索引不完整 | 项目属性确认 “Index all files”；执行 Index → Rebuild |
| Eclipse 提示工程格式转换 | 本工程使用旧版 pathentry 格式（与 CMake CDT4 相同），若目标 CDT 版本不兼容，用该版本 Eclipse 新建一个 Makefile 工程作为模板替换 `cmake/eclipse/*.in` |
