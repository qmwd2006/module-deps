# module-deps

基于 CMake 的 C++ 模块依赖与头文件可见性管理。

## 概念

**模块** = 一个包含 `inc/` 或 `src/` 的目录：

| 目录内容 | 生成的 target 类型 |
| --- | --- |
| `src/` 里有 `main.cpp`（`main.cc/.cxx/.c`） | 可执行文件 |
| 有 `src/`（无 main） | `STATIC` 库 |
| 只有 `inc/` | `INTERFACE`（纯头文件）库 |

- `<module>/inc` 是对外暴露的头文件根目录（消费者的 include 根）。
- `<module>/src` 是实现源文件。

## 用法

把 `cmake/` 加入模块路径后 `include(module_deps)`，然后每个模块调用一次：

```cmake
list(APPEND CMAKE_MODULE_PATH "${CMAKE_CURRENT_SOURCE_DIR}/cmake")
include(module_deps)

#       模块            依赖...
module_deps(code/infra/i1)
module_deps(code/tools/t1 code/infra/i1)
module_deps(code/tools/t2 code/tools/t1)
module_deps(code/bin/b1   code/tools/t1 code/tools/t2)
```

- 第一个参数是要定义的模块；
- 其余参数是它**显式依赖**（允许 `#include`、允许链接）的模块。

## 可见性规则（由编译器强制）

一个模块编译时只拥有两类 include 根：

1. 自己的 `<module>/inc`
2. `module_deps()` 中列出的每个依赖的 `<dep>/inc`

因此：

- **只有显式声明的模块才能 include 对方头文件**。未声明的模块头文件根本不在 include 路径上，`#include` 会直接报 `No such file or directory`。
- **依赖不传递**。若 `t2 -> t1 -> i1`，`t2` 能 include `t1` 的头文件，但**不能** include `i1` 的头文件，除非 `t2` 自己也列出 `i1`。

实现原理：依赖通过 `target_link_libraries(<target> PRIVATE <dep>)` 链接。`PRIVATE` 使依赖的 include 目录只用于编译**当前** target，而不会继续传递给链接当前 target 的其他模块 —— 这正是「不传递」的关键。静态库私有的链接依赖会以 `$<LINK_ONLY:...>` 形式继续参与最终链接（保证符号可解析），但它的头文件路径不会泄漏。

> **头文件依赖严格不传递。** 纯头文件模块没有自己的编译单元，它声明的依赖只可能通过其公共头文件间接到达使用方（即传递），因此 `module_deps()` 直接**拒绝**给纯头文件模块声明依赖（配置期报错）。若需要依赖关系，请给该模块加 `src/` 使其成为编译型库，或把共享头文件移入某个编译型模块。

## 顺序无关

`module_deps()` 可以按任意顺序调用：链接在顶层目录处理结束后用 `cmake_language(DEFER)` 统一解析，因此可以先写依赖方、后写被依赖方。但每个依赖最终都必须被声明。

## 构建与测试

```bash
cmake -S . -B build
cmake --build build -j
./build/code__bin__b1        # 输出: 10 11
ctest --test-dir build --output-on-failure
```

`tests/` 下的用例验证可见性规则：

| 用例 | 期望 | 说明 |
| --- | --- | --- |
| `positive_t2` | 编译通过 | 直接依赖 t2，可 include `t2/tool2.hpp` |
| `positive_i1` | 编译通过 | 直接依赖 i1，可 include `i1/math.hpp` |
| `positive_headeronly` | 编译通过 | 无依赖的纯头文件模块仍可用 |
| `neg_transitive_i1` | 编译失败 | 只依赖 t2，却 include 间接依赖 i1 → `No such file`（两跳） |
| `neg_transitive_t1` | 编译失败 | 只依赖 t2，却 include t2 的私有依赖 t1 → `No such file`（一跳） |
| `neg_sibling_t2` | 编译失败 | 只依赖 t1，却 include 兄弟模块 t2 → `No such file` |
| `neg_header_only_dep` | 配置失败 | 纯头文件模块声明依赖被 `module_deps()` 拒绝 |

## 目录结构

```
cmake/module_deps.cmake        # 核心函数
CMakeLists.txt                 # 示例依赖图
code/infra/i1/{inc,src}
code/tools/t1/{inc,src}        # depends i1
code/tools/t2/{inc,src}        # depends t1
code/bin/b1/src/main.cpp       # depends t1, t2
tests/                         # 可见性正/负用例
```

## 配置项

- `MODULE_DEPS_SOURCE_ROOT`（cache，默认 `CMAKE_SOURCE_DIR`）：解析相对模块路径的根目录。
