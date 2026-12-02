# OBS 33.0.3 无前端 SDK

基于 `my-33.0.3-dev`（`f2aa9ce69`）。在 OBS 仓库根目录执行命令。macOS arm64 和 Windows x64 各输出一份包含开发文件、运行时和插件的 SDK 归档。

## 1. 编译

```sh
git submodule update --init --recursive
```

这条命令将 Git 子模块初始化并更新到当前 OBS 提交记录的版本。`--recursive` 同时处理嵌套子模块。

各平台先用 `cmake --preset … -B …` 读取仓库的预设、检查依赖并生成构建工程。`-B` 指定当前仓库下的构建目录。`-D` 用于覆盖预设或项目默认值：

| 参数 | 作用 |
| --- | --- |
| `-DENABLE_FRONTEND=OFF` | 跳过 OBS Studio 界面和应用程序 |
| `-DENABLE_CORE_MODULES=ON` | 保留各平台可用的 OBS 功能插件 |
| `-DENABLE_SCRIPTING=OFF` | 关闭 Lua 和 Python 脚本支持 |
| `-DENABLE_BROWSER=OFF` | 关闭基于 CEF 的浏览器来源 |
| `-DENABLE_VST=OFF` | 关闭依赖 Qt 的 VST 音效插件 |
| `-DENABLE_WEBSOCKET=OFF` | 关闭依赖 Qt 的 WebSocket 远控插件 |

首次构建或切换分支后使用干净的构建目录，避免旧的 CMake 缓存和插件产物进入归档。配置结束时看 `Enabled Modules` 和 `Disabled Modules`，确认本次有哪些模块会参与构建。部分 OBS 插件在配置或编译阶段仍需要 Qt，打包脚本会排除这些插件及 Qt 运行时。

### macOS arm64

需要 CMake 3.28+ 和带 macOS 26.5+ SDK 的 Xcode 26.5+。依赖由仓库 preset 准备。构建目录和 Xcode DerivedData 均位于仓库内。

```sh
xcodebuild -version
xcrun --sdk macosx --show-sdk-version

cmake --preset macos -B build_host_macos_33_0_3 \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DENABLE_FRONTEND=OFF -DENABLE_CORE_MODULES=ON \
  -DENABLE_SCRIPTING=OFF -DENABLE_BROWSER=OFF \
  -DENABLE_VST=OFF -DENABLE_WEBSOCKET=OFF

xcodebuild -project build_host_macos_33_0_3/obs-studio.xcodeproj \
  -scheme ALL_BUILD -configuration RelWithDebInfo \
  -derivedDataPath "$PWD/build_host_macos_33_0_3/DerivedData" \
  -parallelizeTargets build
```

1. `xcodebuild -version` 查看当前选中的 Xcode 版本。
2. `xcrun --sdk macosx --show-sdk-version` 查看该工具链使用的 macOS SDK 版本。
3. `cmake --preset macos …` 生成 `obs-studio.xcodeproj`。`CMAKE_OSX_ARCHITECTURES=arm64` 指定 Apple Silicon 构建。
4. `xcodebuild … build` 编译生成的工程。`-scheme ALL_BUILD` 构建 libobs、图形后端和已启用插件。`-configuration RelWithDebInfo` 选择带调试信息的优化构建。`-derivedDataPath` 把 Xcode 缓存和中间文件放到项目构建目录，`-parallelizeTargets` 允许独立目标并行编译。

### Windows x64

需要 CMake 4.2+、Visual Studio 18 2026 的 C++ 开发工具（含仓库指定的 MSVC ATL 工具集）和 Windows SDK 10.0.26100.0。依赖由仓库 preset 准备。以下在 PowerShell 执行。

```powershell
cmake --preset windows-x64 -B build_host_win_33_0_3 -DENABLE_FRONTEND=OFF -DENABLE_CORE_MODULES=ON -DENABLE_SCRIPTING=OFF -DENABLE_BROWSER=OFF -DENABLE_VST=OFF -DENABLE_WEBSOCKET=OFF
cmake --build build_host_win_33_0_3 --config RelWithDebInfo --parallel
```

1. `cmake --preset windows-x64 …` 按 x64 preset 生成 Visual Studio 工程。
2. `cmake --build …` 调用生成器编译默认目标。`--config RelWithDebInfo` 选择带调试信息的优化配置，`--parallel` 启用并行构建。

### Linux 参考

Ubuntu 可用以下命令编译。需要 Ninja、Extra CMake Modules、FFmpeg 8.0+ 及已启用插件的开发依赖。依赖包名称见 [Ubuntu CI 脚本](../.github/scripts/utils.zsh/setup_ubuntu)。

```sh
cmake --preset ubuntu -B build_host_linux_33_0_3 \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo \
  -DENABLE_FRONTEND=OFF -DENABLE_CORE_MODULES=ON \
  -DENABLE_SCRIPTING=OFF -DENABLE_BROWSER=OFF \
  -DENABLE_VST=OFF -DENABLE_WEBSOCKET=OFF

cmake --build build_host_linux_33_0_3 --parallel
```

1. `cmake --preset ubuntu …` 生成 Ninja 构建文件。Ninja preset 使用单配置生成器，优化和调试信息通过配置阶段的 `CMAKE_BUILD_TYPE=RelWithDebInfo` 选择。
2. `cmake --build … --parallel` 调用 Ninja 并行构建默认目标。

如需额外插件，备齐依赖后可在配置命令加 `-DENABLE_LIBFDK=ON`。Ubuntu preset 默认关闭 AJA 和 WebRTC，可分别启用 `ENABLE_AJA`、`ENABLE_WEBRTC`。Linux 上的 JACK 和 sndio 也可分别通过 `ENABLE_JACK`、`ENABLE_SNDIO` 开启。

## 2. 打包

编译成功后，在对应平台运行脚本。脚本导出 SDK、整理运行时、生成归档和 SHA-256 校验文件。输出在对应构建目录的 `release/`。

| 平台 | 命令 | 归档 |
| --- | --- | --- |
| macOS arm64 | `./libobs-sdk/package-libobs-macos.sh` | `libobs-33.0.3-macos-arm64.tar.gz` |
| Windows x64 | `.\libobs-sdk\package-libobs-windows.ps1` | `libobs-33.0.3-windows-x64.zip` |

自定义路径时，macOS 脚本接受位置参数 `BUILD_DIR DEPS_DIR`，Windows 脚本接受 `-BuildDir` 和 `-DepsDir`。依赖目录应指向本次构建用的 OBS 预编译依赖。

两个脚本都把本次构建的 `RelWithDebInfo` 产物收集到临时目录，再生成归档和校验文件。SIMDe 头文件和第三方许可证来自同次构建使用的预编译依赖。两边都过滤 `frontend-tools`、`aja-output-ui`、`decklink-output-ui`、`decklink-captions`、`obs-vst`、`obs-websocket` 和 `obs-browser`。已编译的 AJA、DeckLink 核心模块仍可入包。

### macOS arm64

1. **导出开发文件。** 用 `cmake --install` 安装 libobs 的 `Development` 组件，得到带头文件、CMake 配置和核心资源的 `Frameworks/libobs.framework`，并验证核心二进制包含 arm64。
2. **收集运行时。** OpenGL、Metal、前端兼容库和 OBS 预编译依赖中的动态库及 framework 放进 `Frameworks/`。完整插件 bundle 放进 `PlugIns/`，录制辅助程序放进 `MacOS/`，已生成的系统扩展放进 `Library/SystemExtensions/`。
3. **检查并归档。** 用 `otool -L` 检查收集到的二进制是否引用 Qt。使用 `tar.gz` 保留 framework 的符号链接。自研宿主按相同目录名将运行文件部署到 `.app/Contents/`。虚拟摄像头系统扩展按宿主要求单独部署，正式分发时按宿主要求签名。

### Windows x64

1. **导出开发文件。** 分别安装 libobs 和 `w32-pthreads` 的 `Development` 组件，收集导入库、头文件和 CMake 配置。
2. **安装运行时。** 安装顶层 CMake 的 `Runtime` 组件，沿用 OBS 的 `bin/64bit/`、`core/` 和 `data/` 布局。`bin/64bit/` 放核心及图形后端 DLL、录制辅助程序和从 OBS 预编译依赖复制的第三方 DLL。`core/` 按模块存放插件和对应资源，`data/` 保存核心资源。Qt 模块目录从临时打包目录移除。
3. **检查并归档。** 脚本校验必要文件并检查归档内有没有 Qt DLL，再生成 ZIP。发布前对包内 DLL 运行 `dumpbin /DEPENDENTS`，确认导入表也没有引用 Qt。宿主 EXE 放在 `bin/64bit/`，目标环境需提供相应的 MSVC 运行库。

## 3. 在新 C++ 项目验证

把对应平台归档解压到新项目的 `vendor/libobs/`。建议先用下面的程序冒烟测试，通过后再增加画面、插件和业务逻辑。

```cpp
#include <filesystem>
#include <iostream>
#include <string>

#include <obs.h>

int main()
{
    const auto config_dir = std::filesystem::temp_directory_path() / "my-obs-host";
    std::filesystem::create_directories(config_dir);
    const auto config = config_dir.generic_u8string();
    if (!obs_startup("en-US", config.c_str(), nullptr)) {
        std::cerr << "obs_startup failed\n";
        return 1;
    }
    std::cout << "libobs " << obs_get_version_string() << '\n';
    obs_shutdown();
    return 0;
}
```

```cmake
cmake_minimum_required(VERSION 3.28)
project(MyObsHost LANGUAGES CXX)
find_package(libobs CONFIG REQUIRED)
if(APPLE)
  add_executable(my_obs_host MACOSX_BUNDLE main.cpp)
  set_target_properties(my_obs_host PROPERTIES
    BUILD_WITH_INSTALL_RPATH TRUE
    INSTALL_RPATH "@executable_path/../Frameworks")
else()
  add_executable(my_obs_host main.cpp)
endif()
target_compile_features(my_obs_host PRIVATE cxx_std_17)
target_link_libraries(my_obs_host PRIVATE OBS::libobs)
```

将示例分别保存为 `main.cpp` 和 `CMakeLists.txt`。CMake 配置时设置 `CMAKE_PREFIX_PATH`，并用 `libobs_DIR` 指向 `libobsConfig.cmake` 所在目录。

**macOS arm64**：

```sh
obs_sdk="$PWD/vendor/libobs"
cmake -S . -B build -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -Dlibobs_DIR="$obs_sdk/Frameworks/libobs.framework/Resources/cmake" \
  -DCMAKE_PREFIX_PATH="$obs_sdk"
cmake --build build --parallel

obs_contents="$PWD/build/my_obs_host.app/Contents"
cp -RP "$obs_sdk/Frameworks" "$obs_sdk/PlugIns" "$obs_contents/"
cp -p "$obs_sdk/MacOS/obs-ffmpeg-mux" "$obs_contents/MacOS/"
"$obs_contents/MacOS/my_obs_host"
```

**Windows x64**（PowerShell）：

```powershell
$obsSdk = "$PWD/vendor/libobs"
$obsConfig = Get-ChildItem $obsSdk -Recurse -Filter libobsConfig.cmake | Select-Object -First 1
if (-not $obsConfig) { throw 'SDK 中缺少 libobsConfig.cmake' }
cmake -S . -B build -G "Visual Studio 18 2026" -A x64 "-Dlibobs_DIR=$($obsConfig.DirectoryName)" "-DCMAKE_PREFIX_PATH=$obsSdk"
cmake --build build --config RelWithDebInfo --parallel

New-Item -ItemType Directory "$PWD/build/run" -Force | Out-Null
Copy-Item "$obsSdk/bin", "$obsSdk/core", "$obsSdk/data" "$PWD/build/run/" -Recurse -Force
Copy-Item "$PWD/build/RelWithDebInfo/my_obs_host.exe" "$PWD/build/run/bin/64bit/"
Push-Location "$PWD/build/run/bin/64bit"
try { & ./my_obs_host.exe } finally { Pop-Location }
```

Windows 的 CMake 配置还会查找 `w32-pthreads`。需要单独定位时，把 `w32-pthreads_DIR` 指向包内相应配置文件的目录。

示例只验证核心库的链接、初始化和退出。确认能打印 OBS 版本并正常退出后，再增加 `obs_reset_audio()`、`obs_reset_video()` 和显式插件加载。macOS 的最小 C++ 初始化流程此前已验证。发布前在干净环境验证图形后端和所需插件，再做一次实际录制和推流测试。若要支持低版本系统或特定硬件，将相应环境纳入验证。Windows 步骤待在 Windows x64 环境实跑。

## 4. 发布

将两平台归档及其 `.sha256` 文件上传同一个 GitHub Release（例如 `sdk-33.0.3.1`），附对应源码提交与再分发所需资料。新 C++ 仓库在 CI 中按平台下载固定版本、校验并解包到 `vendor/libobs/`。参见 [GitHub Releases 文档](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository)。
