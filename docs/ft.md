# 功能测试（examples/simple1/ft/）

`examples/simple1/ft/` 存放跨模块/端到端功能测试，使用 GoogleTest，并由 `module_deps_ft()` 作为 module 组织。

## 目录约定

```text
examples/simple1/ft/
├── CMakeLists.txt
├── infra/
│   └── i1_basic/
│       ├── src/main.cpp          # GTest 启动入口
│       ├── src/i1_basic_test.cpp
│       └── data/                 # 可选
└── tools/
    └── t3_pipeline/
        ├── src/main.cpp
        └── src/t3_pipeline_test.cpp
```

- 一个 `ft/<domain>/<case>/` 目录 = 一个测试模块；
- 必须有 `src/main.cpp`（`InitGoogleTest` + `RUN_ALL_TESTS`）；
- 测试依赖在 `ft/CMakeLists.txt` 中显式声明；
- `ft` 是 layer 最顶层，只能依赖 `code/`，不能被 `code/` 依赖。

## CMake

```cmake
find_package(GTest REQUIRED)

module_deps_ft(ft/infra/i1_basic code/infra/i1)
module_deps_ft(ft/tools/t3_pipeline
  code/tools/t3 code/libs/l2)
```

`module_deps_ft()` 会：

1. 校验目录以 `ft/` 开头且存在 `src/main.cpp`；
2. 调用 `module_deps()`（因此复用非传递可见性、层校验、静态 include 检查）；
3. 链接 `GTest::gtest`；
4. 用 `gtest_discover_tests()` 把每个 `TEST()` 注册到 CTest，标签 `ft`，默认 `TIMEOUT 60`；
5. 标记 `MODULE_DEPS_TEST_ONLY`，安装/导出/依赖图默认跳过。

可选参数：

```cmake
module_deps_ft(ft/tools/t3_pipeline
  code/tools/t3 code/libs/l2
  TIMEOUT 120
  WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/data")
```

## 运行

```bash
./build.sh --clean            # 构建并跑全部测试（含 ft）
./build.sh --ft               # 只跑 functional 测试
ctest --test-dir build -L ft --output-on-failure
```

## 规则

- 测试直接 `#include` 的每个 code 模块都必须在 `module_deps_ft(...)` 中声明；不能借由 `t3` 间接获得 `l2` 的头。
- `ft` 测试只能链接库模块；不能依赖 `code/bin/*` 可执行文件。需要验证可执行文件时，用 CTest：
  ```cmake
  add_test(NAME ft_bin_b1 COMMAND code_bin_b1)
  set_tests_properties(ft_bin_b1 PROPERTIES
    LABELS ft PASS_REGULAR_EXPRESSION "10 11")
  ```
- 不要把 GTest 头放进 `ft/*/inc/` 公共头；GTest 只用于测试源。
- `MODULE_DEPS_ENABLE_FT=OFF` 可在没有 GTest 的环境关闭 ft。

## 示例

```cpp
// ft/infra/i1_basic/src/i1_basic_test.cpp
#include <gtest/gtest.h>
#include "i1/math.hpp"

TEST(I1Basic, Add) { EXPECT_EQ(i1::add(2, 3), 5); }
```
