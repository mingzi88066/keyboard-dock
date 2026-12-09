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

包由 `apelin/build.sh` 通过 `apelin_project_build` 构建（外部构建，无 Theos）：
clang 编译 `Sources/*.m` 为 `KBDock.dylib`，`SourcesPrefs/*.m` + `Sources/KBSettings.m`
为 `KBDockPrefs` 偏好面板，`ldid -S` 签名后打包为 deb。

```sh
# 在 Apelin 里：apelin_project_build（debug / release，roothide 目标）
```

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

未复刻：常用语/文本分组、剪贴板历史（原版由独立的 `NiceLogXPasted` 注入
`pasted` 进程实现）、翻译、应用排除名单、按钮主题库。
