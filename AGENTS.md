# AGENTS.md

工作区：外部构建（external）。不装 Theos，不用 Logos。

## 构建

- `apelin_project_build` 会跑 `apelin/build.sh`（由 `apelin-project.json` 的
  `external` 声明）。脚本自己编译、签名、打包，只产出 `com.apelin.keyboarddock`。
- 目标：两个包都编 arm64 + arm64e 后 lipo；每个切片链接后必须过 `tools/macho-fix.py`
  （补 arm64e 头 + 重签），否则 arm64e 进程加载会报 wrong architecture。
- 依赖 SDK 里的公开框架；私有类一律 `objc_getClass` 运行时取。

## 目录

- `Sources/` — 插件本体（`Tweak.m` 挂钩与布局、`KBDockBar.m` 按钮栏、
  `KBActions.m` 动作、`KBSettings.m` 设置与动作表、`KBDock.h` 公共接口）
- `SourcesPrefs/` — 设置面板（PSListController 子类，代码建行）
- `Resources/KBDock.plist` — 注入过滤器（com.apple.UIKit + springboard）
- `Resources/Prefs/` — 面板 Info.plist 与 PreferenceLoader 入口
- `vendor/` — substrate 头文件/链接桩、Preferences 头文件与桩（来自 Apelin
  开发扩展，MIT）；不要写设备绝对路径
- `Ref/` — 原版 deb 解包参考，`.gitignore` 忽略，不进包

## 实测事实（iOS 17.0.2, iPhone16,2）

- 键盘在 App 进程里是 `UITextEffectsWindow → UIInputSetContainerView →
  UIInputSetHostView`；内部 `_UIRemoteKeyboardPlaceholderView`（键区）+
  `UIKeyboardDockView`（地球/听写行，占底部一条）。
- 系统键盘那条 strip 约 45–83pt；第三方输入法（讯飞）通常没有 strip，
  此时加高 host 视图，App 的键盘让位会跟着更新。
- 注入了 `com.apple.UIKit`，故所有 UIKit 进程（含 SpringBoard）都会加载。

## 新增模块（1.3.0）

- `Sources/KBClipboard.m` — 在 `UIPasteboard` 的 `setString:` / `setStrings:` /
  `setItems:` 写入侧记录历史，避免读剪贴板触发 iOS 16 的粘贴提示。
- `Sources/KBEditMenu.m` — `-[UIResponder buildMenuWithBuilder:]` 注入「常用语」子菜单。
- `tools/build-linux.sh` — 纯 Linux 交叉编译（SDK + clang + `ld64-shim.sh`），
  产出 `packages/*.deb`，roothide 与 rootless 各一个。

## 验证

- `apelin_package_confirm_loaded` 用 target `SpringBoard` + `respring: true`。
- 行为检查：打开备忘录/信息，点输入框，`apelin_screen_read_tree` 里应看到
  「全选/复制/剪切/粘贴/撤销」「左移/右移/换行/输入法/关闭」两行按钮，
  y 坐标在键盘底部 strip 内。
