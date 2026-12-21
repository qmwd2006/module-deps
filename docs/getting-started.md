# 快速开始

本文只覆盖最短上手路径；完整能力见 [`../README.md`](../README.md)。

## 1. 前置条件

- CMake >= 3.20，C++17 编译器（GCC/Clang）
- 可选：`ccache`（自动启用）、`protoc` + libprotobuf 开发头（protobuf）、GTest / Google Benchmark（`module_deps_test` / `module_deps_bench`）

## 2. 构建与运行

```bash
./build.sh                 # 构建 examples/simple1（独立项目）
./build.sh --clean         # 先清理 build/
./build.sh --framework-tests  # 框架回归测试（root harness）
./build.sh --no-strict     # 关闭 STRICT_PUBLIC_HEADERS
./build.sh --no-ccache     # 关闭 ccache
./build.sh --eclipse       # 生成 Eclipse CDT 工程（详见 docs/eclipse.md）
./build.sh --ft            # 只跑 ft/ 功能测试

# 或手动
cmake -S . -B build && cmake --build build -j && ctest --test-dir build --output-on-failure
```

示例在 `examples/simple1`；产物：`build/simple1/<arch>/release/code_bin_b1`（`10 11`）、`code_bin_b2`（`6 8 OK 13 5`）。

CMake Presets：

```bash
cmake --preset default && cmake --build --preset default -j && ctest --preset default
```

## 3. 模型：模块 = 目录

| 目录 | 含义 |
|---|---|
| `<module>/inc/` | 公共头（消费者拿到的 include 根） |
| `<module>/src/` | 实现源；含 `main.*` 即可执行文件 |
| `<module>/proto/` | 可选，`.proto` 自动用 `protoc` 生成并编译 |

- 模块身份 = 相对源码根的路径，如 `code/tools/t1`。
- target 名 = 路径把 `/` 换成 `_`，如 `code_tools_t1`（命名空间下加前缀 `<ns>__`）。
- 头文件路径按「模块 inc 根 + 你自己的子目录」引用，例如 `#include "t1/tool1.hpp"`。

## 4. 最小接入（3 步）

```cmake
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(module_deps)

# 1) 每个模块声明一次；第一个参数是自身，其余是允许 include 的直接依赖
module_deps(code/infra/i1)
module_deps(code/tools/t1 code/infra/i1)

# 2) 可选：配置期静态检查（未调用时 finalize 会自动跑非严格版）
module_deps_check()

# 3) 可选：安装/导出
module_deps_install()
```

依赖必须**先于**使用方声明（或至少在同一次 configure 中最终声明到；链接在 finalize 统一解析）。

## 5. 写第一个模块

```bash
mkdir -p examples/simple1/code/hello/inc/hello examples/simple1/code/hello/src
```

```cpp
// examples/simple1/code/hello/inc/hello/hello.hpp
#pragma once
namespace hello { int value(); }
```

```cpp
// examples/simple1/code/hello/src/hello.cpp
#include "hello/hello.hpp"
namespace hello { int value() { return 42; } }
```

在根 `CMakeLists.txt` 的 `module_deps_check()` 之前加入：

```cmake
module_deps(code/hello)
```

再加一个可执行模块：

```cpp
// examples/simple1/code/bin/hello/src/main.cpp
#include <iostream>
#include "hello/hello.hpp"
int main() { std::cout << hello::value() << "\n"; }
```

```cmake
module_deps(code/bin/hello code/hello)
```

重新 configure/build 后运行 `build/simple1/<arch>/release/code_bin_hello`（输出 `42`）。

也可以用脚手架：

```bash
./scripts/new_module.sh --root examples/simple1 code/tools/mylib code/infra/i1
./scripts/new_module.sh --root examples/simple1 --exe code/bin/myapp code/infra/i1
```

脚本会自动创建目录并把 `module_deps(...)` 插入到 `module_deps_check()` 之前。

## 6. 依赖规则（重点）

- 模块**只能** include 自己 `inc/` 与**显式声明依赖**的 `inc/`。
- **include 不传递**：`b2 -> t3 -> l2` 时，`b2` 不能直接 include `l2` 的头，除非 `b2` 自己声明 `l2`。
- 违反时报 `No such file or directory`（编译期），或由 `module_deps_check()` 在配置期给出更清晰的错误。
- 纯头文件模块（只有 `inc/`）不能声明依赖；需要依赖就加 `src/`。
- `inc/` 公共头不要 include 同模块 `src/`、`PRIVATE_INCLUDE` 或 `INTERNAL_INCLUDE` 下的头（严格模式下会报错）。
- 模块内部头用 `PRIVATE_INCLUDE`（仅自身）或 `INTERNAL_INCLUDE`（自身 + 直接依赖）加入；不要再塞进 `inc/`。

## 7. 常用可选能力

```cmake
# 层校验（底 -> 顶；依赖只能同层或更低层）
module_deps_layers(code/infra code/libs code/tools code/bin)

# 每模块编译/链接参数（include 目录不可设置）
module_deps_options(code/tools/t1
  DEFINITIONS T1_FAST_PATH=1
  COMPILE_OPTIONS -Wall
  LINK_OPTIONS -Wl,--no-undefined
  STANDARD 20
  UNITY ON
  PRIVATE_INCLUDE private
  INTERNAL_INCLUDE internal
  GENERATED_INCLUDE ${CMAKE_CURRENT_BINARY_DIR}/gen)

# 项目级默认参数（必须在第一次 module_deps 之前调用；INTERFACE 模块自动跳过）
module_deps_default_options(
  DEFINITIONS PROJECT_STRICT=1
  CXX_COMPILE_OPTIONS -Wall -Wextra -Werror=return-type
  C_COMPILE_OPTIONS -Wall -Werror=implicit-function-declaration
  LINK_OPTIONS -Wl,--as-needed
  LINK_LIBRARIES extra_static_lib
  INCLUDE code ft
  EXCLUDE third_party)

# 外部 target（PUBLIC 让公共头用到的外部头也传播）
module_deps_link(code/tools/t1 PUBLIC fmt::fmt)

# 单测 / 基准（<module>/test、<module>/bench）
module_deps_test(code/hello)
module_deps_bench(code/hello)

# 依赖图 / 审计
module_deps_export_graph("${CMAKE_BINARY_DIR}/graph.json")
module_deps_export_includes("${CMAKE_BINARY_DIR}/includes.json")
```

## 8. 排错速查

| 现象 | 原因/处理 |
|---|---|
| `No such file or directory` | 依赖未声明，或依赖未先声明；补 `module_deps()` 或调整顺序 |
| `not a declared dependency` | `module_deps_check()` 命中相对路径/未声明 include |
| `header-only module ... cannot declare dependencies` | 纯头文件模块加了依赖；加 `src/` |
| `INCLUDE_DIRS is not allowed` | include 根固定；用 `PRIVATE_INCLUDE` / `INTERNAL_INCLUDE` / `GENERATED_INCLUDE` |
| 私有头被消费者 include | 检查模块是否把内部头放到了 `inc/`；应改用 `PRIVATE_INCLUDE` 或 `INTERNAL_INCLUDE` |
| `layer violation` | 依赖指向了更高层；调整层序或依赖 |
| `cannot analyze computed #include` | `#include MACRO` 无法静态解析（warning，不影响编译） |
| 头文件检查很慢 | 扫描缓存位于 `build/module_deps_scan_cache.txt`，删除可强制重扫 |

## 9. 下一步

- 完整 API 与设计：`README.md`
- 示例依赖图与 79 个测试：`CMakeLists.txt`、`tests/`、`ft/`
- CI：`.github/workflows/ci.yml`