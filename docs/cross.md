# 交叉编译与多变体

一个 CMake build tree 只能使用一个工具链；每个 `(arch, variant)` 使用独立目录：

```text
build/simple1/
├── x86_64/{release,debug,asan}
└── aarch64/{release,debug,asan}
```

## 工具链

```text
cmake/toolchains/x86_64-linux-gnu.cmake
cmake/toolchains/aarch64-linux-gnu.cmake
```

```bash
# 本机 aarch64 构建 aarch64
./build.sh --arch aarch64 --variant release

# x86_64 主机交叉构建 aarch64（需 g++-aarch64-linux-gnu）
./build.sh --arch aarch64 --variant release
```

`build.sh` 自动判断：

- `ARCH` 与主机一致 → 使用本机编译器；
- `ARCH` 与主机不同 → 使用 `cmake/toolchains/<arch>-linux-gnu.cmake`；
- 交叉构建默认 `MODULE_DEPS_ENABLE_FT=OFF`（测试二进制不能直接执行）。

也可直接使用 presets：

```bash
cmake --preset x86_64-release
cmake --build --preset x86_64-release -j

cmake --preset aarch64-cross       # x86 主机交叉
cmake --build --preset aarch64-cross -j
```

## 变体

`MODULE_DEPS_VARIANT`：`release`、`debug`、`asan`、`tsan`、`coverage`。

```bash
./build.sh --arch x86_64 --variant debug
./build.sh --arch aarch64 --variant release
```

变体文件在 `cmake/variants/<variant>.cmake`：设置 `CMAKE_BUILD_TYPE`、sanitizer/coverage 等编译链接选项。产品开关可继续用：

```cmake
if(MODULE_DEPS_VARIANT STREQUAL "full")
  add_compile_definitions(MODULE_DEPS_PRODUCT_FULL=1)
endif()
```

## 架构专用源码

模块可放：

```text
code/<module>/src/
├── common.cpp
└── arch/
    ├── common/*.cpp
    ├── x86_64/*.cpp
    └── aarch64/*.cpp
```

`module_deps` 只编译：

- `src/` 下除 `src/arch/**` 外的源；
- `src/arch/common/**`；
- `src/arch/${MODULE_DEPS_TARGET_ARCH}/**`。

静态 include 检查同样只扫描被选中的架构目录。

## 交叉测试

默认交叉构建只构建、不跑测试。需要跑测试时：

```bash
sudo apt install qemu-user-static
MODULE_DEPS_EMULATOR="qemu-aarch64;-L;/usr/aarch64-linux-gnu" \
  ./build.sh --arch aarch64 --variant debug --with-ft
```

## 安装

按架构/变体分离前缀：

```bash
./build.sh --arch x86_64 --variant release --install install/x86_64/release
./build.sh --arch aarch64 --variant release --install install/aarch64/release
```

## 验证

```bash
file build/simple1/x86_64/release/code_bin_b1   # x86-64
file build/simple1/aarch64/release/code_bin_b1  # ARM aarch64
```

CI 中的 `arch-build` 矩阵分别构建 `x86_64` 与 `aarch64`，并用 `file` 校验 ELF 架构。
