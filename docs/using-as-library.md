# 在自己的项目中使用 module_deps

## 安装

```bash
cmake -S . -B build/package -DMODULE_DEPS_BUILD_TESTS=OFF
cmake --install build/package --prefix /opt/module-deps
```

安装内容只包含可复用 CMake API 和脚本，不包含 `examples/`、`tests/`。

## find_package 方式

```cmake
find_package(module_deps 1.2 CONFIG REQUIRED)
list(APPEND CMAKE_MODULE_PATH "${MODULE_DEPS_CMAKE_DIR}")
include(module_deps)

# 可选：架构/变体配置
include("${MODULE_DEPS_CMAKE_DIR}/module_deps_variant.cmake")

module_deps_layers(code/infra code/libs code/tools code/bin ft)
module_deps(code/infra/i1)
module_deps(code/tools/t1 code/infra/i1)
```

安装包提供：

```text
MODULE_DEPS_CMAKE_DIR
MODULE_DEPS_TOOLCHAIN_DIR
MODULE_DEPS_VARIANT_DIR
MODULE_DEPS_SCRIPT_DIR
MODULE_DEPS_TEMPLATE_DIR
MODULE_DEPS_VERSION
```

## 源码树 / add_subdirectory 方式

```cmake
list(APPEND CMAKE_MODULE_PATH "${module_deps_SOURCE_DIR}/cmake")
include(module_deps)
```

FetchContent 示例：

```cmake
include(FetchContent)
FetchContent_Declare(module_deps SOURCE_DIR /path/to/module-deps)
FetchContent_MakeAvailable(module_deps)
list(APPEND CMAKE_MODULE_PATH "${module_deps_SOURCE_DIR}/cmake")
include(module_deps)
```

## 工具链与变体

```bash
cmake -S . -B build \
  -DCMAKE_TOOLCHAIN_FILE=/opt/module-deps/share/module_deps/cmake/toolchains/aarch64-linux-gnu.cmake \
  -DMODULE_DEPS_TARGET_ARCH=aarch64 \
  -DMODULE_DEPS_VARIANT=release
```

## 脚本

安装后的脚本：

```bash
/opt/module-deps/share/module_deps/scripts/new_module.sh \
  --root /path/to/my-project code/tools/mylib code/infra/i1
```

`gen_eclipse.cmake`、`verify_eclipse_headless.sh`、`coverage.sh` 同理；`coverage.sh`
对自定义项目使用：

```bash
coverage.sh --project-root /path/to/my-project --source-dir /path/to/my-project \
            --build-dir /path/to/my-project/build/coverage --no-build
```

## 示例

`examples/simple1`、`examples/simple2` 是独立项目；直接：

```bash
cmake -S examples/simple1 -B build/simple1
cmake --build build/simple1 -j
```
