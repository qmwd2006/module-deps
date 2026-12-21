# module-deps

基于 CMake 的 C++ 模块依赖与头文件可见性管理。可复用核心在仓库根；示例在 `examples/simple1`、`examples/real-leveldb`（以及后续 `examples/simple2`）。

> 首次使用请看 **[docs/getting-started.md](docs/getting-started.md)**（最短上手路径）。本文是完整参考。

## 概念

**模块** = 一个包含 `inc/`、`src/` 或 `proto/` 的目录：

| 目录内容 | 生成的 target 类型 |
| --- | --- |
| `src/` 里有 `main.cpp`（`main.cc/.cxx/.c`） | 可执行文件 |
| 有 `src/`（无 main）或 `proto/` | 库（默认 `STATIC`，`BUILD_SHARED_LIBS=ON` 时为 `SHARED`） |
| 只有 `inc/` | `INTERFACE`（纯头文件）库 |

- `<module>/inc` 是对外暴露的头文件根目录（消费者的 include 根）。
- `<module>/src` 是实现源文件。
- `<module>/proto` 是 protobuf 定义，`protoc` 生成的 `.pb.h` 作为模块公共头。

## 用法

把 `cmake/` 加入模块路径后 `include(module_deps)`，然后每个模块调用一次：

```cmake
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(module_deps)

#       模块            依赖...
module_deps(code/infra/i1)
module_deps(code/infra/i2)
module_deps(code/infra/log code/infra/i2)
module_deps(code/tools/t1 code/infra/i1)
module_deps(code/tools/t2 code/tools/t1)
module_deps(code/libs/l1  code/infra/i1)
module_deps(code/libs/l2  code/infra/i1 code/libs/l1)
module_deps(code/tools/t3 code/libs/l1 code/libs/l2 code/infra/log)
module_deps(code/bin/b1   code/tools/t1 code/tools/t2)
module_deps(code/bin/b2   code/tools/t3 code/libs/l2 code/infra/i1)
```

- 第一个参数是要定义的模块；
- 其余参数是它**显式依赖**（允许 `#include`、允许链接）的模块。

示例依赖图（含菱形 `l2 -> l1 -> i1` 且 `l2 -> i1`、多层链 `b2 -> t3 -> l2 -> l1 -> i1`）：

```mermaid
graph LR
  i1[code/infra/i1]
  i2[code/infra/i2]
  log[code/infra/log]
  t1[code/tools/t1]
  t2[code/tools/t2]
  l1[code/libs/l1]
  l2[code/libs/l2]
  t3[code/tools/t3]
  b1[code/bin/b1]
  b2[code/bin/b2]
  log --> i2
  t1 --> i1
  t2 --> t1
  l1 --> i1
  l2 --> i1
  l2 --> l1
  t3 --> l1
  t3 --> l2
  t3 --> log
  b1 --> t1
  b1 --> t2
  b2 --> t3
  b2 --> l2
  b2 --> i1
```

### 外部/第三方依赖

内部模块用 `module_deps`；外部 target 用 `module_deps_link` 挂到模块上，可指定可见性：

```cmake
find_package(Threads REQUIRED)
module_deps_link(code/tools/t1 Threads::Threads)            # 默认 PRIVATE（只在 .cpp 用）
# 若公共头 include 了外部 header-only 库，用 PUBLIC 让消费者也能 include：
module_deps_link(some/module PUBLIC nlohmann_json::nlohmann_json)
```

- `PRIVATE`（默认）：外部 target 的 include/链接只在编译本模块时使用；
- `PUBLIC`：外部依赖随模块一起传播（公共头用到外部库时使用）；
- `INTERFACE`：仅传播（header-only 模块强制 `INTERFACE`）。

### 模块级编译/链接参数

按模块设置**编译参数**与**链接参数**（`module_deps_options`）：

```cmake
module_deps_options(code/tools/t1
  DEFINITIONS T1_FAST_PATH=1      # 宏，PRIVATE
  COMPILE_OPTIONS -Wall           # 编译选项，PRIVATE
  LINK_OPTIONS -Wl,--no-undefined # 链接选项，PUBLIC（最终链接可见）
  LINK_DIRS build/libs/t1         # 链接目录，PUBLIC 但仅含 BUILD_INTERFACE（不导出）
  STANDARD 20                     # C++ 标准（target_compile_features cxx_std_20）
  UNITY ON                        # CMake Unity build（按模块合并编译单元）
  PRIVATE_INCLUDE private         # 仅本模块可见的私有头
  INTERNAL_INCLUDE internal       # 本模块及直接依赖可见，不向公共消费者导出
  GENERATED_INCLUDE ${CMAKE_CURRENT_BINARY_DIR}/gen) # 生成头目录（构建接口）
```

支持 `$<CONFIG:...>` 生成器表达式，例如 `COMPILE_OPTIONS $<$<CONFIG:Debug>:-O0>`。

**头文件目录不可任意设置**：公共 include 根仍固定为自身 `inc/` + 已声明依赖，传入 `INCLUDE_DIRS` 会配置期报错。受控扩展点有三种：`PRIVATE_INCLUDE`（仅本模块）、`INTERNAL_INCLUDE`（本模块 + 直接依赖，不导出）、`GENERATED_INCLUDE`（生成头，构建接口可见）。纯头文件模块无编译单元，不能使用 `PRIVATE_INCLUDE`/`INTERNAL_INCLUDE`，但可用 `GENERATED_INCLUDE`。

### 项目级默认编译/链接参数

如果所有自有模块都要加同一套告警宏和链接参数，不必逐个调用 `module_deps_options`：

```cmake
module_deps_default_options(
  DEFINITIONS PROJECT_STRICT=1
  PUBLIC_DEFINITIONS API_VERSION=1
  CXX_COMPILE_OPTIONS -Wall -Wextra -Werror=return-type
  C_COMPILE_OPTIONS -Wall -Werror=implicit-function-declaration
  LINK_OPTIONS -Wl,--as-needed
  LINK_DIRS /opt/project/lib
  LINK_LIBRARIES extra_static_lib
  INCLUDE code ft
  EXCLUDE third_party code/legacy
)
```

- 必须在当前 namespace 第一次 `module_deps()` 之前调用；
- 只应用到可编译 target；`INTERFACE` header-only 模块自动跳过；
- `INCLUDE` / `EXCLUDE` 是按模块路径前缀匹配；
- `CXX_COMPILE_OPTIONS` / `C_COMPILE_OPTIONS`（以及对应的 `CXX_DEFINITIONS` / `C_DEFINITIONS`）按语言过滤；
- 默认选项是基线，后续 `module_deps_options(<module> ...)` 可覆盖。


**C 模块**：模块含 `.c` 源时需项目启用 C 语言（`project(... LANGUAGES C CXX)` 或目录内 `enable_language(C)`）；否则 `module_deps()` 报清晰错误。`c_module` 用例验证 C 库被 C++ 模块消费。

### 分层校验（可选）

按「层前缀」约束依赖方向（底 → 顶），依赖只能指向同层或更低层：

```cmake
module_deps_layers(code/infra code/libs code/tools code/bin)   # 底 → 顶
```

- 层 = 模块路径匹配到的最长已声明前缀；模块必须落在某一层内。
- 若声明了层，`A -> B` 要求 B 的层序 ≤ A 的层序，否则配置期报 `layer violation`。
- 主工程已按 `infra → libs → tools → bin` 启用校验；`layer_ok` / `neg_layer` 用例覆盖。

### 单测 / 基准 / 脚手架

```cmake
enable_testing()
module_deps(tests/fixtures/gtest_mod)
module_deps_test(tests/fixtures/gtest_mod)   # <module>/test/*.cpp + GTest::gtest_main，注册 ctest
module_deps_bench(tests/fixtures/bench_mod)  # <module>/bench/*.cpp + benchmark::benchmark
```

- GTest / Google Benchmark 在首次使用时按需 `find_package`。
- 脚手架：

```bash
./scripts/new_module.sh --root examples/simple1 code/tools/mylib code/infra/i1
./scripts/new_module.sh --root examples/simple1 --exe code/bin/myapp code/infra/i1
```

脚本会创建 `inc/<name>/<name>.hpp` + `src/<name>.cpp`（`--exe` 则 `src/main.cpp`），并在 `module_deps_check()`/`module_deps_install()` 之前插入 `module_deps(...)` 声明。`new_module_script` 用例验证。

### 功能测试（ft/）

`ft/` 用 `module_deps_ft()` 组织跨模块/端到端测试：

```cmake
find_package(GTest REQUIRED)
module_deps_ft(ft/infra/i1_basic code/infra/i1)
module_deps_ft(ft/tools/t3_pipeline code/tools/t3 code/libs/l2)
```

- 每个 `ft/<domain>/<case>/` 必须有 `src/main.cpp`（GTest 启动入口）；
- 依赖显式声明，遵守非传递可见性；`ft` 为最顶层 layer；
- 自动 `gtest_discover_tests`，标签 `ft`，默认 60s 超时；
- `MODULE_DEPS_TEST_ONLY`：安装/导出/依赖图不包含 ft。

```bash
./build.sh --ft
ctest --test-dir build -L ft --output-on-failure
```

详见 [docs/ft.md](docs/ft.md)。

### Protobuf 支持

把 `.proto` 放到 `<module>/proto/` 下即自动接入 `protoc`：

```
code/proto/api/proto/greeting.proto   # -> 生成 greeting.pb.cc / greeting.pb.h
```

- 配置期运行 `protoc --cpp_out` 生成到构建目录，`.pb.cc` 编入模块库（支持 `proto/` 子目录与同模块/跨模块 import）；
- 生成的 `.pb.h` 作为模块**公共头**暴露（BUILD 与 INSTALL 都带上）；
- protobuf 作为外部依赖以 **PUBLIC** 传播（消费者需要 protobuf 头/库），导出时 `Config.cmake` 自动 `find_dependency(<protobuf 包> CONFIG)`；
- 优先使用 protobuf 的 CMake CONFIG 包（现代 protobuf 链接需 abseil，自带依赖），找不到再回退 `FindProtobuf`。

**跨模块 import**：模块 A 的 proto 可 `import "other.proto"`，只要 A 通过 `module_deps` 声明依赖拥有该 proto 的模块 B（B 需先于 A 声明）。protoc 会把依赖链上的 proto 目录加入 `--proto_path`；但**生成头不传递**——消费 A 生成头的模块必须同时声明 B（否则找不到 `other.pb.h`），保持非传递可见性。`protobuf_import`/`neg_proto_import_transitive` 用例验证这一点。

依赖：系统需有 `protoc` 与 libprotobuf 开发头（如 `protobuf-dev`）。

### 单头文件库（如 nlohmann/json）

单头文件库直接作为 **header-only 模块**：把唯一的头放进 `inc/`，模块无需 `src/`、无依赖即可用。仓库已 vendoring `nlohmann/json`（3.11.3, MIT）：

```
code/third_party/json/inc/nlohmann/json.hpp
```

```cmake
module_deps(code/third_party/json)                       # header-only，无依赖
module_deps(code/tools/mytool code/third_party/json)     # 源码里 #include <nlohmann/json.hpp>
```

依赖它的模块在编译期获得该 `inc` 根；头文件依赖依旧不传递（消费者需自己声明依赖）。`json` 用例编译使用 `nlohmann::json` 的库与可执行文件，`json_run` 运行输出 `{"hello":"world","n":42}`。

### 静态检查（默认强制）

编译器只能挡住「头文件不在 include 路径」的情况；相对路径 `#include "../../other/inc/x.hpp"` 能绕过 include 路径隔离。`module_deps_check()` 在配置期扫描每个模块 `inc/`、`src/` 里的 `#include`，解析到具体文件，若落到「自身或已声明依赖」之外的模块就报错。

**默认强制**：即使不显式调用，`_module_deps_finalize` 也会自动执行一次（非严格版）；显式调用可指定严格模式。系统/未知头文件忽略。

**扫描缓存**：解析出的 `#include` 按文件缓存到 `<build>/module_deps_scan_cache.txt`，以 mtime+size 失效、跨 configure 复用；已删除文件的条目在下次 configure 时自动清理；配置日志输出 `include scan cache: N hits, M misses`。删除该文件可强制全量重扫。**计算式 include**（如 `#define H "x.h"` 后 `#include H`）无法静态解析，会在配置期给出 warning，而不是静默忽略。

```cmake
module_deps_check(STRICT_PUBLIC_HEADERS)   # inc/ 下的头不得 include 其他模块，也不得 include 自身 src/ 私有头
```

> 本示例主工程**默认严格**：`option(MODULE_DEPS_STRICT_HEADERS ... ON)` → 执行 `module_deps_check(STRICT_PUBLIC_HEADERS)`；`build.sh` 默认 `ON`，`--no-strict` 关闭。`neg_public_header_leak`、`neg_public_includes_private`、`neg_auto_check` 分别验证「跨模块泄漏」「公共头引自身私有头」「未显式调用也自动检查」。

### 安装与导出

调用 `module_deps_install()` 后即可 `cmake --install`，把全部模块打包成标准 CMake 包：

```cmake
module_deps_install()
```

安装布局（`<target>` 即模块 target，如 `code_tools_t2`）：

```
include/<target>/...                 # 每个模块独立 include 根
lib/lib<target>.a
bin/<exe>
lib/cmake/<PROJECT_NAME>/{<PROJECT_NAME>Config,ConfigVersion,Targets}.cmake
```

下游消费：

```cmake
find_package(module_deps_example CONFIG REQUIRED)
target_link_libraries(app PRIVATE module_deps_example::code_tools_t2)
```

导入 target 只暴露自身 `include/<target>`，其依赖以 `$<LINK_ONLY:...>` 传递（只参与链接、不传播头文件路径）——**非传递隔离在安装后依然成立**。`install_export` 用例验证：正向消费者输出 `11`；只链接 t2 却 include i1 的消费者编译失败（`No such file`）。

若模块通过 `module_deps_link` 链接了导入 target（如 `Threads::Threads`），导出后下游同样需要该包；用 `FIND_DEPENDENCIES` 让生成的 `Config.cmake` 自动 `find_dependency`：

```cmake
find_package(Threads REQUIRED)
module_deps_link(code/tools/t1 Threads::Threads)
module_deps_install(FIND_DEPENDENCIES Threads)   # Config.cmake 里自动 find_dependency(Threads)
```

### Monorepo 命名空间隔离

一个 CMake 构建里可放多个独立组件，各有自己的源码根/命名空间/包——即使**模块相对路径完全相同也不冲突**：

```cmake
# 组件 alpha 的 CMakeLists.txt（由 add_subdirectory(alpha) 引入）
module_deps_namespace(alpha ROOT "${CMAKE_SOURCE_DIR}/alpha")
module_deps(util)             # -> target alpha__util
module_deps(app util)         # -> target alpha__app
module_deps_check(STRICT_PUBLIC_HEADERS)
module_deps_export_graph("${CMAKE_BINARY_DIR}/alpha-graph.json" NAMESPACE alpha)
module_deps_install(PACKAGE alpha_pkg NAMESPACE alpha)
```

- `module_deps_namespace(<name> [ROOT <dir>])`：为本目录及子目录设定命名空间与源码根；
- 目标名加前缀 `<ns>__`；注册表、检查、图、安装均按命名空间隔离；
- `module_deps_install(NAMESPACE <ns> PACKAGE <pkg>)` 生成独立包；`module_deps_export_graph(..., NAMESPACE <ns>)` 只导出该组件；
- 各命名空间仅能引用自身模块（跨命名空间依赖不允许）。`monorepo` 用例：两个组件都有 `util`/`app`，分别构建运行 `alpha:1`、`beta:2` 并各自安装 `alpha_pkg`/`beta_pkg`。

### 依赖图导出

```cmake
module_deps_export_graph("${CMAKE_BINARY_DIR}/graph.json")            # 默认 JSON
module_deps_export_graph("${CMAKE_BINARY_DIR}/graph.dot" DOT)        # Graphviz
module_deps_export_graph("${CMAKE_BINARY_DIR}/graph.mmd" MERMAID)    # Mermaid
# NAMESPACE <ns> 只导出单个组件；不传且存在多个命名空间时合并导出
```

三种格式都基于同一依赖图：JSON 供 CI/工具，DOT/Mermaid 供文档可视化；`graph_export` 用例校验三者结构。多个命名空间且不传 `NAMESPACE` 时合并导出，JSON 每条含 `"namespace"` 字段，DOT/Mermaid 用 `ns::module` 标签区分。

审计「声明依赖 vs 实际 include」：

```cmake
module_deps_export_includes("${CMAKE_BINARY_DIR}/module-includes.json")
```

每个模块输出 `declared`（声明依赖）、`actual`（实际 include 到的模块）、`undeclared`（include 了但没声明，违规）、`unused`（声明了但没用）。示例输出：

```json
{"module":"code/tools/t2","declared":["code/tools/t1"],"actual":["code/tools/t1"],"undeclared":[],"unused":[]}
```

`includes_export` 用例校验：i1 无 include、t1→i1、t2→t1、b1→{t1,t2}，且 `undeclared`/`unused` 均为空。多命名空间且不传 `NAMESPACE` 时合并导出，每条加 `"namespace"` 字段（`monorepo` 用例验证）。

## 可见性规则（由编译器强制）

一个模块编译时只拥有两类 include 根：

1. 自己的 `<module>/inc`
2. `module_deps()` 中列出的每个依赖的 `<dep>/inc`

因此：

- **只有显式声明的模块才能 include 对方头文件**。未声明的模块头文件根本不在 include 路径上，`#include` 会直接报 `No such file or directory`。
- **依赖不传递**。若 `t2 -> t1 -> i1`，`t2` 能 include `t1` 的头文件，但**不能** include `i1` 的头文件，除非 `t2` 自己也列出 `i1`。

实现原理：依赖通过 `target_link_libraries(<target> PRIVATE <dep>)` 链接。`PRIVATE` 使依赖的 include 目录只用于编译**当前** target，而不会继续传递给链接当前 target 的其他模块 —— 这正是「不传递」的关键。静态库私有的链接依赖会以 `$<LINK_ONLY:...>` 形式继续参与最终链接（保证符号可解析），但它的头文件路径不会泄漏。

> **头文件依赖严格不传递。** 纯头文件模块没有自己的编译单元，它声明的依赖只可能通过其公共头文件间接到达使用方（即传递），因此 `module_deps()` 直接**拒绝**给纯头文件模块声明依赖（配置期报错）。若需要依赖关系，请给该模块加 `src/` 使其成为编译型库，或把共享头文件移入某个编译型模块。

依赖图在链接解析阶段还会做以下配置期校验：

- 模块依赖自身（`A -> A`）；
- 循环依赖（`A -> B -> A`）；
- 把可执行模块当作依赖（可执行文件不可被链接）；
- target 名碰撞（如 `a/b_c` 与 `a_b/c` 归一后同名）会自动消歧为 `..._<hash>` 并打印提示，不再报错。

## 顺序无关

`module_deps()` 可以按任意顺序调用：链接在顶层目录处理结束后用 `cmake_language(DEFER)` 统一解析，因此可以先写依赖方、后写被依赖方。但每个依赖最终都必须被声明。

## 构建与测试

```bash
cmake -S . -B build
cmake --build build -j
./build/simple1/<arch>/release/code_bin_b1   # 输出: 10 11
ctest --test-dir build --output-on-failure
```

或直接用脚本：

```bash
./build.sh                              # 构建 examples/simple1（独立示例）
./build.sh --framework-tests            # 构建并运行 79 个框架回归用例
./build.sh --clean -i /tmp/prefix       # 清理后构建测试，再安装到 /tmp/prefix
./build.sh --test-only                  # 仅跑测试
./build.sh --no-strict                  # 关闭 STRICT_PUBLIC_HEADERS 检查
./build.sh --no-ccache                  # 关闭 ccache（即使已安装）
./build.sh --ft                         # 只跑 ft/ 功能测试（ctest -L ft）
./build.sh --example simple1            # 指定独立示例（默认 simple1）
./build.sh --example real-leveldb       # 真实 LevelDB 多模块示例
./build.sh --coverage                   # coverage 变体 + gcovr 报告
./build.sh --arch aarch64 --variant release   # 构建 build/simple1/aarch64/release
./build.sh --arch x86_64 --variant debug      # 构建 build/simple1/x86_64/debug
./build.sh --preset aarch64-cross            # 交叉 preset
./build.sh --eclipse                    # 生成 Eclipse CDT 工程（默认 <repo>/.eclipse）
./build.sh --eclipse --eclipse-dir DIR  # 指定 Eclipse 工程目录
```

ccache：`module_deps` 包含即生效（默认 `MODULE_DEPS_USE_CCACHE=ON`），所有 include 它的项目（含测试子工程）都用 ccache；`--no-ccache` 或 `-DMODULE_DEPS_USE_CCACHE=OFF` 关闭。

或用 CMake Presets（`CMakePresets.json`）：

```bash
cmake --preset default && cmake --build --preset default -j && ctest --preset default
cmake --preset debug          # Debug
cmake --preset no-strict      # 关闭严格头检查
```

CI：`.github/workflows/ci.yml` 在 push/PR 上装好 `cmake/g++/protobuf` 后运行 `./build.sh --clean` 并校验 presets。

`tests/` 下的用例验证可见性规则：

| 用例 | 期望 | 说明 |
| --- | --- | --- |
| `positive_t2` | 编译通过 | 直接依赖 t2，可 include `t2/tool2.hpp` |
| `positive_i1` | 编译通过 | 直接依赖 i1，可 include `i1/math.hpp` |
| `positive_headeronly` | 编译通过 | 无依赖的纯头文件模块仍可用 |
| `positive_trailing_slash` | 编译通过 | 路径带尾斜杠仍映射到同一 target |
| `positive_check` | 编译通过 | 合法依赖图通过 `module_deps_check()` |
| `positive_check_strict` | 编译通过 | 公共头自包含，通过严格检查 |
| `positive_external_link` | 编译通过 | `module_deps_link` 挂外部 target |
| `external_public` | 编译通过 | `module_deps_link(... PUBLIC ...)` 让公共头用的外部头向外传播 |
| `external_private_fail` | 编译失败 | 外部依赖 PRIVATE 时，消费者编译不过（不传播） |
| `shared` / `shared_run` | 通过 | `BUILD_SHARED_LIBS=ON` 构建共享库并运行 `10 11` |
| `shared_install` | 通过 | 共享库包安装后由消费者 `find_package` 链接运行（输出 11） |
| `positive_module_options` | 编译通过 | `module_deps_options` 的 `DEFINITIONS` 生效 |
| `default_options` / `default_options_public` | 通过 | `module_deps_default_options` 定义/公共宏生效 |
| `default_options_link` | 通过 | 默认链接目录、库与链接选项生效 |
| `default_options_interface` | 通过 | 默认选项不会进入 INTERFACE 模块 |
| `default_options_exclude` | 通过 | `EXCLUDE` 前缀排除模块 |
| `default_options_order` | 配置失败 | 默认选项必须在模块声明前调用 |
| `default_options_language` | 通过 | `CXX_COMPILE_OPTIONS` / `C_COMPILE_OPTIONS` 只作用于对应语言 |
| `module_options_language` | 通过 | `CXX_DEFINITIONS` / `C_DEFINITIONS` 只作用于对应语言 |
| `module_options_language` | 通过 | `CXX_DEFINITIONS` / `C_DEFINITIONS` 只作用于对应语言 |
| `c_module` | 编译通过 | `.c` 模块（启用 C）被 C++ 模块消费 |
| `std_standard` | 编译通过 | `STANDARD 20` 让模块用 C++20（项目默认 17） |
| `linkopts` | 通过 | `LINK_OPTIONS` 进入链接命令且可运行 |
| `protobuf` | 编译通过 | `proto/` 代码生成、公共头暴露、可执行程序链接运行（9） |
| `protobuf_import` / `protobuf_import_run` | 通过 | 跨模块 `import "base.proto"`，运行输出 `7` |
| `neg_proto_import_transitive` | 编译失败 | 只依赖 proto_ext 时 `base.pb.h` 不可见（生成头不传递） |
| `json` | 编译通过 | 依赖 header-only 的 nlohmann/json 单头模块 |
| `json_run` | 运行 | 输出 `{"hello":"world","n":42}` |
| `json_vendored` | 通过 | vendored nlohmann 是真正单头文件（无 sibling include） |
| `run_b2` | 运行 | `b2` 输出 `6 8 OK 13 5`（多层+菱形依赖） |
| `ft`（i1_basic、t3_pipeline） | 运行 | `module_deps_ft` + GTest，4 个 TEST 通过（`ctest -L ft`） |
| `arch_sources` | 通过 | `src/arch/<arch>` 只选择当前 `MODULE_DEPS_TARGET_ARCH`，不重复链接 |
| `neg_transitive_i1` | 编译失败 | 只依赖 t2，却 include 间接依赖 i1 → `No such file`（两跳） |
| `neg_transitive_t1` | 编译失败 | 只依赖 t2，却 include t2 的私有依赖 t1 → `No such file`（一跳） |
| `neg_sibling_t2` | 编译失败 | 只依赖 t1，却 include 兄弟模块 t2 → `No such file` |
| `neg_header_only_dep` | 配置失败 | 纯头文件模块声明依赖被拒绝 |
| `neg_self_dep` | 配置失败 | 模块依赖自身被拒绝 |
| `neg_cycle` | 配置失败 | 循环依赖被拒绝 |
| `neg_exe_dep` | 配置失败 | 依赖可执行模块被拒绝 |
| `neg_relative_bypass_check` | 配置失败 | 相对路径绕过 include 路径被 `module_deps_check()` 捕获 |
| `neg_public_header_leak` | 配置失败 | 公共头 include 依赖头，被严格检查拒绝 |
| `name_collision` | 通过 | `a/b_c` 与 `a_b/c` 归一冲突自动消歧（`..._<hash>`），两库均构建 |
| `neg_options_headeronly` | 配置失败 | 纯头文件模块设置编译选项被拒绝 |
| `neg_options_include_dirs` | 配置失败 | `INCLUDE_DIRS` 被拒绝（include 根固定） |
| `neg_c_language` | 配置失败 | 有 `.c` 但未启用 C 语言时清晰报错 |
| `neg_public_includes_private` | 配置失败 | 公共头 include 自身 `src/` 私有头被拒绝（strict） |
| `private_include` | 通过 | `PRIVATE_INCLUDE` 私有头仅模块自身可见 |
| `private_include_leak` | 编译失败 | 消费者 include 依赖模块的私有头 → `No such file` |
| `internal_include` | 通过 | `INTERNAL_INCLUDE` 对直接依赖可见 |
| `internal_transitive` | 编译失败 | `INTERNAL_INCLUDE` 不传递到间接依赖 → `No such file` |
| `generated_include` | 通过 | `GENERATED_INCLUDE` 生成头可编译 |
| `generated_public` | 通过 | 生成头对直接依赖可见 |
| `neg_auto_check` | 配置失败 | 未显式调用 `module_deps_check()` 也会在 finalize 自动检查 |
| `proto_install` | 通过 | protobuf 包安装后由 `find_dependency(protobuf CONFIG)` 消费成功 |
| `proto_import_install` | 通过 | 跨模块 proto import 的包安装后消费成功（输出 6；消费者链接两个模块） |
| `linkdirs_install` | 通过 | `LINK_DIRS` 不泄漏绝对路径进导出包 |
| `monorepo` | 通过 | 两组件同名模块各自命名空间共存、独立构建/安装，并由独立消费者 `find_package` 使用；合并依赖图与 include 报告包含两命名空间 |
| `unit_helpers` | 通过 | `_module_deps_plain_target`/`_module_deps_target_lookup`/`_module_deps_ns_key` 单元校验 |
| `scan_cache` | 通过 | 第二次 configure 命中 include 扫描缓存（hits > 0） |
| `scan_cache_prune` | 通过 | 删除文件后其缓存条目在下次 configure 被清理 |
| `computed_include` | 通过 | 宏拼接的 `#include` 触发配置期 warning（不静默忽略） |
| `install_export` | 通过 | 安装后 `find_package` 消费成功，且非传递隔离仍成立 |
| `graph_export` | 通过 | 依赖图 JSON 自洽；DOT/Mermaid 节点与边和 JSON 一致 |
| `includes_export` | 通过 | 实际 include == 声明依赖，且与依赖图一致 |
| `external_dep_install` | 通过 | 导出包 `find_dependency(Threads)` 自动生效 |
| `layer_ok` | 通过 | 同层/向下依赖合法（`module_deps_layers`） |
| `neg_layer` | 配置失败 | 向上层依赖被 `layer violation` 拒绝 |
| `gtest_case` / `gtest_run` | 通过 | `module_deps_test` 生成 GTest 可执行并运行通过 |
| `bench_case` | 通过 | `module_deps_bench` 生成 Google Benchmark 可执行 |
| `unity_build` | 通过 | `module_deps_options(UNITY ON)` 实际启用 Unity 编译 |
| `new_module_script` | 通过 | 脚本创建模块并在 `module_deps_check()` 前插入声明 |
| `leveldb_app` / `ft_leveldb_*` | 运行 | real-leveldb：DB Put/Get、C API、memenv、leveldbutil；7 个测试 |
| `real-leveldb` | 通过 | LevelDB P4：internal/private 头、C API/memenv/tools、安装包消费、presets、benchmark、coverage、交叉构建 |
| `real-leveldb-eclipse` | 通过 | CI 用真实 Eclipse headless 导入 LevelDB 工程并校验索引 |
| `eclipse_project` | 通过 | 从 `compile_commands.json` 生成 `.project/.cproject`，树形链接与 include/define 校验通过 |

## 覆盖率

```bash
./build.sh --coverage
# 输出 build/simple1/<arch>/coverage/coverage/{coverage.txt,coverage-branches.txt,coverage.xml,index.html}
```

覆盖率报告范围是 `code/`（行 + 分支）；`ft/` 仅作为测试执行者，不计入报告（运行 `run_b1`、`run_b2` 和 `ctest -L ft`）；完整集成测试仍用普通 `./build.sh --clean`。需要 `gcovr`。详见 [docs/coverage.md](docs/coverage.md)。

## 作为库使用（独立项目集成）

仓库根是可安装的 `module_deps` CMake 包；`examples/` 只是独立示例。

```bash
cmake -S . -B build/package -DMODULE_DEPS_BUILD_TESTS=OFF
cmake --install build/package --prefix /opt/module-deps
```

使用者项目：

```cmake
find_package(module_deps 1.2 CONFIG REQUIRED)
list(APPEND CMAKE_MODULE_PATH "${MODULE_DEPS_CMAKE_DIR}")
include(module_deps)
```

源码树方式：`list(APPEND CMAKE_MODULE_PATH "/path/to/module-deps/cmake")` + `include(module_deps)`。
详见 [docs/using-as-library.md](docs/using-as-library.md)。

## 交叉编译与多变体

- toolchain：`cmake/toolchains/{x86_64,aarch64}-linux-gnu.cmake`
- variant：`cmake/variants/{release,debug,asan,tsan,coverage}.cmake`
- 每个 `(arch, variant)` 使用独立 `build/simple1/<arch>/<variant>`；
- `module_deps` 支持 `src/arch/<arch>/` 架构专用源码；
- 交叉构建默认关闭 ft；可用 qemu 并 `--with-ft` 运行。

```bash
./build.sh --arch x86_64 --variant release
./build.sh --arch aarch64 --variant release
```

详见 [docs/cross.md](docs/cross.md)。

## Eclipse 工程

CMake 自带的 Eclipse 生成器以 build 目录为工程根且对 target 级 include 支持不完整。本项目改为由 `compile_commands.json` 生成：

```bash
./build.sh --eclipse                      # -> <repo>/.eclipse（gitignore）
./build.sh --eclipse --eclipse-dir DIR    # 指定工程文件目录
```

- 工程用 linked resources 镜像示例源码树（`examples/simple1/code/`、`ft/` …）；
- include/define/std 全部来自真实编译命令，含模块 `inc/`、protobuf gen 目录与编译器内置宏；
- 生成器：`scripts/gen_eclipse.cmake`（模板 `cmake/eclipse/*.in`）；
- 详见 [docs/eclipse.md](docs/eclipse.md)。

## 目录结构

```
CMakeLists.txt                 # 框架测试 harness（不参与示例构建）
build.sh                       # 通用构建脚本（--example/--framework-tests）
cmake/module_deps.cmake        # 可复用核心函数
cmake/toolchains/              # x86_64/aarch64 toolchains（可复用）
cmake/variants/                # release/debug/asan/tsan/coverage（可复用）
cmake/eclipse/{project,cproject}.in  # Eclipse 模板（可复用）
scripts/                       # new_module / gen_eclipse / verify_eclipse / coverage
tests/                         # module_deps 框架回归用例（可复用）
examples/
├── simple1/
│   ├── CMakeLists.txt         # 示例依赖图（10 个模块）
│   ├── code/
│   │   ├── infra/i1/{inc,src} # 基础数学
│   │   ├── infra/i2/{inc,src} # 字符串
│   │   ├── infra/log/{inc,src}# depends i2
│   │   ├── tools/t1/{inc,src} # depends i1
│   │   ├── tools/t2/{inc,src} # depends t1
│   │   ├── libs/l1/{inc,src}  # depends i1
│   │   ├── libs/l2/{inc,src}  # depends i1,l1
│   │   ├── tools/t3/{inc,src} # depends l1,l2,log
│   │   ├── bin/b1/src/main.cpp
│   │   ├── bin/b2/src/main.cpp
│   │   └── third_party/json/inc
│   └── ft/                    # 功能测试（module_deps_ft + GTest）
├── simple2/                   # 后续示例
└── real-leveldb/              # 真实 LevelDB 多模块示例（P4）
    ├── CMakeLists.txt
    ├── CMakePresets.json
    ├── code/app/
    ├── ft/{leveldb_smoke,leveldb_c_api,leveldb_memenv}/
    ├── bench/leveldb/
    ├── package_consumer/
    └── third_party/leveldb/{api,port,util,table,db,capi,memenv,tools}
```

## 配置项

- `MODULE_DEPS_SOURCE_ROOT`（普通变量，默认 `CMAKE_SOURCE_DIR`）：解析相对模块路径的根目录；在 `include(module_deps)` 之前赋值即可覆盖。不使用 cache，避免污染构建缓存。
