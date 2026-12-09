# 键盘 Dock 栏 (KeyboardDockPlus)

在 iOS 键盘下方加一排可自定义的多功能按钮，用于替代「地球 / 听写」那一行。
功能与交互参考 NiceLogX（`com.niceios.nicelogx13`）的「键盘 Dock 栏快捷键」，
代码为独立重写，不含原二进制或资源。

## 功能

- 键盘底部按钮栏，默认两行，每行 5 个按钮，位置与行数可调（1–3 行）
- 17 种动作：全选、标记、复制、剪切、粘贴、退格、清空、关闭键盘、撤销、重做、
  光标左移/右移、输入法切换、听写、换行、文首、文末；每个按钮位置可选任意一种或留空
- 按钮宽度/高度/圆角/字号/图标大小/粗体/背景色/文字颜色/边框颜色可调
- 隐藏系统地球与听写图标
- **常用语分组**：10 个分组，按钮类型选「文本分组」后点击弹出该组常用语，点一条直接插入
- **剪贴板历史**：复制即记录（在 `UIPasteboard` 写入侧挂钩，不读剪贴板，**不会触发 iOS 16 的"已粘贴"提示**），条数可配，点历史条目直接插入
- **选中文本菜单**：系统编辑菜单里注入「常用语」子菜单（`buildMenuWithBuilder:`，只用公开 API）
- 设置位于「设置 ▸ 键盘 Dock 栏」（PreferenceLoader）

## 实现要点

- 注入 `com.apple.UIKit`（所有 App 进程）与 `com.apple.springboard`
- 唯一挂钩点：`-[UIInputSetHostView layoutSubviews]`。键盘的键区是
  `_UIRemoteKeyboardPlaceholderView`，下方 `UIKeyboardDockView` 是地球/听写那一行。
  本插件在 `UIInputSetHostView` 底部放自己的按钮栏，并隐藏该行的系统按钮。
- 可用空间不足时按「自然高度」加高 host 视图（记录已加高量，避免每次布局累加）；
  实测 App 的键盘让位会跟随更新。
- 动作通过 UIResponder / UITextInput 完成，找不到响应者时经
  `-[UIApplication sendAction:to:from:forEvent:]` 走响应链。
- 设置存于偏好域 `com.apelin.keyboarddock`，改动后发 Darwin 通知
  `com.apelin.keyboarddock/reload`，插件在下次布局时重建按钮栏。

## 构建

两条路，产物一致：

**1) Apelin（原构建方式）**

```sh
# 在 Apelin 里：apelin_project_build（debug / release，roothide 目标）
```

包由 `apelin/build.sh` 通过 `apelin_project_build` 构建（外部构建，无 Theos）：
clang 编译 `Sources/*.m` 为 `KBDock.dylib`，`SourcesPrefs/*.m` + `Sources/KBSettings.m`
为 `KBDockPrefs` 偏好面板，`ldid -S` 签名后打包为 deb。

**2) 纯 Linux 交叉编译（不需要 Theos / macOS）**

```sh
export THEOS=/opt/theos            # 只用它的 SDK 与 ld64 包装器
./tools/build-linux.sh all         # roothide + rootless 两个 deb
./tools/build-linux.sh roothide    # 只出 roothide
```

依赖：iOS SDK（`$THEOS/sdks/iPhoneOS16.5.sdk`）、clang、`tools/ld64-shim.sh`
（把 Apple ld 的 `-iphoneos_version_min` / `-mllvm` 翻译成 `ld64.lld` 认识的
`-platform_version`，放到 `$THEOS/toolchain/linux/iphone/bin/ld64`）。

产物：

```
packages/com.apelin.keyboarddock_1.3.3_iphoneos-arm64e.deb   roothide
packages/com.apelin.keyboarddock_1.3.3_iphoneos-arm64.deb    rootless（/var/jb）
```

两个包里的 dylib 与偏好面板都是 **arm64 + arm64e 双切片**。

> Linux 的 `ld64.lld` 不认 arm64e，链接产物永远是 `cpusubtype=0`（arm64 ALL），
> 且它的经典 bind opcode 流在 arm64e 进程里会被 dyld 判成 `bad bind opcode 0x00`，
> 所以链接改成 `-fixup_chains`（链式修复，和 Apple 给 arm64e 切片用的格式一致）。
> dyld 在 arm64e 进程（SpringBoard / Preferences）里会报
> `missing compatible architecture (have 'arm64', need 'arm64e')` 直接拒绝加载。
> 所以 `tools/macho-fix.py` 会在链接后把 Mach-O 头改成 arm64e 并按
> CodeDirectory 格式重做 ad-hoc 签名（改头会破坏链接器生成的签名）。

`vendor/` 内是 substrate 头文件与链接桩、Preferences 链接桩，均来自 Apelin 的
开发扩展（MIT），与设备上的 jbroot 无关，路径可随越狱重命名。

## 调试

```sh
# 只看本插件的日志
icli log stream --predicate 'subsystem == "com.apelin.keyboarddock"'
```

关键字：`bar built rows=… needed=… strip=…` 表示按钮栏已建立，
`action <id> done` 表示动作已执行。

## 已知差异（相对原版）

- 主题库（原版 6 套 `dockthemes.plist`）未复刻，改为全局样式 + 单按钮覆盖
- 跨设备剪贴板接力未复刻（原版用独立的 `NiceLogXPasted` 注入 `pasted` 进程）
- 翻译（百度 / 谷歌 API）、分词未复刻
- 微信 / QQ 私有输入菜单（`MMMenuItem`）未复刻，只注入系统编辑菜单

逆向过程与原理还原见 [`docs/NiceLogX-逆向分析.md`](docs/NiceLogX-逆向分析.md)。
