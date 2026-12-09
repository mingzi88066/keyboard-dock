# NiceLogX（键盘 Dock 栏快捷键）逆向分析报告

> 分析对象：`com.niceios.nicelogx13-roothide_1.0.2.1-8_iphoneos-arm64e.deb`
> 分析方式：Mach-O 结构解析 + ObjC 段（`__objc_classname` / `__objc_methname` / `__cstring`）提取 + 配置文件样本比对
> 说明：本报告只还原"功能是怎么实现的"，代码部分为**独立重写**，未复制原二进制中的实现代码。

---

## 1. 样本构成

| 项目 | 内容 |
|---|---|
| 包名 | `com.niceios.nicelogx13-roothide` |
| 版本 | `1.0.2.1-8` |
| 架构 | `iphoneos-arm64e`（仅 A12 及以上，roothide 布局） |
| 依赖 | `com.niceios.nicehelper-roothide (>= 6.9)`, `preferenceloader` |

安装后的文件：

```
/Library/MobileSubstrate/DynamicLibraries/NiceLogX.dylib        2.0 MB   主插件
/Library/MobileSubstrate/DynamicLibraries/NiceLogX.plist                过滤器
/Library/MobileSubstrate/DynamicLibraries/NiceLogXPasted.dylib  288 KB   剪贴板接力（注入 pasted 守护进程）
/Library/MobileSubstrate/DynamicLibraries/NiceLogXPasted.plist
/Library/PreferenceBundles/NiceLogXbundle.bundle/              3.4 MB   设置界面（XLForm 构建）
/Library/PreferenceLoader/Preferences/NiceLogXbundle.plist
/var/mobile/Library/NiceiOS/NiceLogX/dockthemes.plist          112 KB   内置 6 套 Dock 主题
/var/mobile/Library/NiceiOS/NiceLogX/icons/*.png                        按钮图标资源
```

主 dylib 的动态库依赖：

```
libobjc / Foundation / CoreFoundation / UIKit / IOKit / CoreTelephony
SpringBoardFoundation / SpringBoardServices / Contacts / ContactsUI
AudioToolbox / CFNetwork / Security / CoreGraphics
@loader_path/.jbroot/usr/lib/libsubstrate.dylib      ← roothide 化的 CydiaSubstrate
@loader_path/.jbroot/usr/lib/libroothide.dylib
/usr/lib/librocketbootstrap.dylib                    ← 跨进程 Darwin 通知
```

`@loader_path/.jbroot/...` 这个加载路径是 roothide 打包器（roothide patcher）改写的典型特征：包内不出现 `/var/jb`，所有绝对路径在运行时通过 jbroot 解析。

---

## 2. 注入方式

两个过滤器 plist 决定了注入范围：

```plist
// NiceLogX.plist
Filter = { Bundles = ( "com.apple.UIKit", "com.apple.springboard" ); }

// NiceLogXPasted.plist
Filter = { Executables = ( "pasted" ); }
```

关键点：**主插件注入的是 `com.apple.UIKit` 这个 bundle**，也就是"凡是加载了 UIKit 的进程"都会注入（所有 App、SpringBoard、部分系统进程）。因此插件是在**宿主 App 进程内**完成键盘相关的全部工作，而不是注入键盘进程（`kbd`）。

`pasted` 是 iOS 通用剪贴板（Universal Clipboard）守护进程，单独注入它是为了拿到 Mac/其它设备同步过来的剪贴板内容。

---

## 3. 类结构（`__objc_classname` 提取，已去除混淆）

| 类 | 作用 |
|---|---|
| `KeyBoardCollectionView` | **Dock 快捷栏本体**（横向 UICollectionView） |
| `DockCollectionViewCell` / `DockCollectionViewsysBtnCell` | Dock 按钮单元格（普通 / 系统图标） |
| `MenuCollectionView` / `MenuAlertCollectionView` | 二级菜单弹层 |
| `WordCollectionViewCell` | 常用语单元格 |
| `KBDTransView` / `KBDTransContentView` | 翻译浮层 |
| `CtrTableViewController` / `CtrCollectViewController` | 通用列表 / 九宫格控制器基类 |
| `MSBIntegrateActionSheet` | 自定义 ActionSheet |
| `PrivateMethods` | 私有 API 封装（取 App 图标等） |
| `KIFAdditions` / `PTFakeTouch` / `KIFGSEventProxy` | 触摸事件合成（模拟点击键盘按键） |
| `UCSxxx`（大量） | 作者用混淆器把业务类名/方法名替换成随机串 |

设置 bundle 内的类（`__objc_classname`）直接暴露了设置页的层级：

```
NiceKbdRootController          设置根页（PreferenceLoader 的 detail）
KBDSettingViewController       "键盘 Dock 栏快捷键" 页
KBDFunctionsViewController     "菜单栏快捷键" 页
CommButtonsViewController      按钮列表
ShortCutButtonsViewController  快捷操作列表
TextButtonViewController       文本分组按钮编辑
IconButtonViewController       图标按钮编辑
CommonlyViewController / CommonlyDetailViewController   常用语分组与条目
KBDtranslateViewController     翻译设置
XLFormRowDescriptorViewController / WBcolor / BdFuncs   XLForm 行与颜色选择
```

---

## 4. 核心原理：键盘底部的 Dock 快捷栏

这是本插件最关键的实现，结论来自以下几组 selector 的组合：

```
UIKeyboardDockView                       ← 被 hook 的系统类
initInView:                              ← 键盘 Dock 的初始化入口
setLeftDockItem: / setRightDockItem:      ← 系统 Dock 项目的设置接口
leftDockItem / rightDockItem / centerDockItem
_dockItemButtonWasTapped:withEvent:      ← 系统 Dock 的点击回调
hideearthmic                             ← 自定义：隐藏地球/听写
getkeyboarddockview                      ← 自定义：取当前 Dock 视图
```

以及属性声明 `T@"UIKeyboardDockView",W,N,V_mydelegate` —— 自定义的 `KeyBoardCollectionView` 持有一个 **weak 的 `UIKeyboardDockView` 引用**。

### 还原出的流程

1. **定位系统 Dock**
   iPhone X 及以上的键盘底部有一行"地球 / 听写"区域，在宿主 App 进程里由 `UIKeyboardDockView` 承载（远程键盘视图之外的本地视图）。插件 hook 它的 `initInView:` / `layoutSubviews`，拿到实例后保存为 weak 引用。

2. **用自定义集合视图覆盖 Dock**
   创建 `KeyBoardCollectionView`（横向 `UICollectionView`），frame 与 Dock 一致（`setFrameForSize:`、`constraintW` 参与了尺寸约束），作为 Dock 的子视图铺上去；同时把系统自带的 globe/mic 按钮隐藏（`hideearthmic`，对应设置里的"隐藏地球和听写图标""隐藏听写键盘图标"）。

3. **布局与位移**
   设置里的"分组列表上下位置 / 左右位置"分别写入 `groupoffsetx` / `groupoffsety`，作用在集合视图的 `contentInset` / 位置约束上；每行列数由 `textgroupitemcount` 附近的配置控制。
   每个按钮的宽高来自主题里的 `width` / `height`（默认 44×32），间隔由 `minimumInteritemSpacing` / `minimumLineSpacing` 控制。

4. **点击 → 动作分发**
   `_dockItemButtonWasTapped:withEvent:` 与 `onItemButtonClick:` / `shortcutAction:` / `longpress:` 构成点击与长按入口：
   - 长按进入 `beginInteractiveMovementForItemAtIndexPath:` 的拖动排序（`lonePressMoving:` / `longPress`）；
   - 单击按 `btntype` 分发：文本分组 → 弹常用语列表；快捷操作 → 直接执行；打开应用 → `openapp`。

5. **执行动作的对象是第一响应者**
   `insertText:` / `deleteBackward` / `selectedTextRange` / `positionFromPosition:offset:` / `undoManager` / `copy:` / `paste:` / `selectAll:` 这些 selector 说明它不经过键盘进程，而是直接操作当前 `UITextInput` / `UIKeyInput` 响应者：
   - 光标左右移：改 `selectedTextRange`；
   - 撤销/重做：`undoManager`；
   - 关闭键盘：`hidekeyboard` → 取消第一响应者；
   - 切换输入法：`UIKeyboardImpl` 的切换输入法接口（`input` / globe 按钮）；
   - 听写：`UIKeyboardImpl` 的听写开关。

   少数场合（需要真正"点"到键盘上的键）才用 `PTFakeTouch` / `KIFAdditions` 合成触摸事件。

> 这也解释了插件说明里的限制："仅支持 iPhone X 系列设备的键盘，且不能与键盘位置下移类插件共用" —— 它依赖那一行 Dock 的位置，键盘被下移就压不到正确位置。

---

## 5. 配置与数据结构

### 路径

```
/var/mobile/Library/Preferences/NiceiOS/NiceLogX.plist     主配置
/var/mobile/Library/Preferences/NiceLogX.plist             兼容旧版
/var/mobile/Library/NiceiOS/NiceLogX/                      数据目录
/var/mobile/Library/NiceiOS/NiceLogX/dockthemes.plist      主题
/var/mobile/Library/NiceiOS/NiceLogX/icons/                图标
/var/mobile/Library/Caches/sk_dockthemes.plist             主题缓存
```

偏好域：`com.niceios.nicelogx13`。

### 主题结构（来自 dockthemes.plist 真实样本）

```json
[
  {
    "name": "default",
    "data": [
      {
        "tag": 1600659885,
        "visible": 1,
        "list": [],                       // 文本分组的内容条目
        "data": {                         // 按钮样式 + 功能
          "btntype": 1,                   // 0 文本分组 / 1 快捷操作 / 2 打开应用
          "title": "切换",
          "icontext": "globe",            // SF Symbol 名
          "iconnamest": "globe",          // 自定义 png 名（icontype=2 时）
          "icontype": 1,                  // 0 不用图标 / 1 Symbol / 2 图片
          "iconcolortp": 1,               // 0 黑白自适应 / 1 默认 / 2 自定义
          "iconcolorvalue": "#F6941D",
          "sbiconsize": 18.0,
          "width": 44.0, "height": 32.0,
          "cradius": 5.0,                 // 圆角
          "fontsize": 11.0, "boldfont": 0,
          "transparency": 0.0,            // 背景透明度 0~100
          "bgcolor": "#FFCC00",
          "bdcolor": "",                  // 边框色
          "textcolor": "",
          "hideappicon": 0,
          "hotkeytype": { "name": "input", "tag": 1011, "img": "globe", "visible": 1 }
        }
      }
    ]
  }
]
```

内置 6 套主题：`default`、`withshortcutkeys`、`pngicon`、`coloricon`、`greencircle`、`iconandtext`。
`tag` 用来标识按钮身份（`1600659885` = 地球/切换，`2` = 历史，`1010` = 普通按钮，`1006` = 复制…），`hotkeytype.tag` 是功能 ID。

`list` 里每条常用语/历史记录：`{text, title, date, id(来源 App bundle id), index, type}`。

### 主要配置键

| 键 | 含义 |
|---|---|
| `commtextenable` | 开启常用语功能 |
| `groupoffsetx` / `groupoffsety` | 分组列表左右/上下位置 |
| `historycounts` | 历史记录条数 |
| `hideearthmic` | 隐藏地球和听写图标 |
| `watchpsb` / `watchsbforcopy` | 监听剪贴板 / 监听 SpringBoard 复制 |
| `exceptcopyapps` | 不记录剪贴板的应用 |
| `transforapps` | 需要翻译的应用 |
| `disablecopytip` | 关闭"已粘贴"提示 |
| `kbdvibration` / `kbdvibrationmode` | 按键振动 |
| `participleon` | 分词功能 |
| `tsenable` | 翻译开关 |

### 跨进程通知

Darwin 通知（`librocketbootstrap` 转发，沙盒进程也能收发）：

```
ntkey_updatehistory        历史记录更新
ntkey_dontcopy             本次复制不记录
ntkey_processrunfeedback   进程启动反馈
ntkey_translateok          翻译完成
com.apple.springboardikjdopoksjw7he32   与 SpringBoard 的自定义通道
```

---

## 6. 剪贴板历史与"接力"

- 主插件在 App 进程里监听 `UIPasteboard`（`generalPasteboard`、`string`、`changeCount`、`watchpsb`），把文本写入当前主题的 `list`，条数上限 `historycounts`，按 `exceptcopyapps` 跳过指定 App。
- `NiceLogXPasted.dylib` 注入 `pasted`，捕获来自 Mac 的通用剪贴板内容，写入同一份数据并通过 `ntkey_updatehistory` 通知各进程刷新；`killall -9 pasted` 用于重置该守护进程。
- `disablecopytip` 用来压制 iOS 16 的"已从其他 App 粘贴"提示。

---

## 7. 选中文本后的菜单注入

三套并行方案，覆盖不同系统/App：

| 目标 | 证据 |
|---|---|
| iOS 16+ 编辑菜单 | `UIEditMenuInteraction`、`_UIEditMenuPresentation`、`_editMenuPresentation:preparedMenuForDisplay:completion:`、`displayMenu:configuration:` |
| iOS 15- 的 CalloutBar | `UICalloutBar`、`UICalloutBarButton`、`m_currentSystemButtons`、`m_extraButtons` |
| 微信 / QQ 自带菜单 | `MMMenuItem` / `MMMenuController` / `QQAIOMenuController`、`com.tencent.xin`、`com.tencent.mqq` |

菜单项由 `getLogxMenuFor:targetmenu:copysel:` 生成，`UIMenu` / `UIAction`（含 `UIMenuOptionsDisplayInline` 的"常用语"子菜单），选中后 `nkbd_sword:`（常用语）/ `nkbd_trans:`（翻译）执行。

---

## 8. 与本仓库实现（KBDock）的对应关系

| 原插件 | 本仓库 |
|---|---|
| `KeyBoardCollectionView` 覆盖 `UIKeyboardDockView` | `KBDockBar`：独立浮层窗口贴在键盘底部 strip 上（见 `Sources/Tweak.m`），只有 `-[UIInputSetHostView layoutSubviews]` 一个挂钩点 |
| `DockCollectionViewCell` | `UIButton` + `UIStackView`（`Sources/KBDockBar.m`） |
| `MenuCollectionView` / `MenuAlertCollectionView` | `KBPresentList`（`Sources/KBPicker.m`） |
| `hotkeytype.name` 动作分发 | `KBActionPerform`（`Sources/KBActions.m`），动作 id 见 `KBSettings.m` |
| 常用语分组 `sk_Commontext2` | `pg%dn` / `pg%dt` 偏好键 + `textgroup1..10` 按钮类型（`KBStore.m` / `KBButtons.m`） |
| 剪贴板历史 | `hisList` + `KBHistoryRecord`，复制时由 `-[UIPasteboard setString:]` 钩子记录（`KBClipboard.m`），**不读剪贴板所以不会弹"已粘贴"提示** |
| 选中文本菜单注入 | `-[UIResponder buildMenuWithBuilder:]` 插入"常用语"子菜单（`KBEditMenu.m`），只用公开 API |
| `dockthemes.plist` 主题库 | 未复刻，按钮样式改为全局样式 + 单按钮覆盖（`KBStyle` + `KBButton.style`） |
| `NiceLogXPasted` + rocketbootstrap 接力 | 未复刻（需要单独注入 `pasted` 的无 UIKit dylib） |
| `PTFakeTouch` 触摸合成 | 未复刻，全部走 `UITextInput` / `UIResponder` 响应链 |

### 与原实现的已知差异

- 微信 / QQ 私有输入菜单（`MMMenuItem` / `QQAIOMenuController`）没有复刻，只处理系统编辑菜单。
- 翻译（百度 / 谷歌 API）与分词没有复刻。
- 主题库（6 套内置主题）没有复刻，改为全局样式 + 单按钮自定义。
- 布局上用「浮层窗口 + 加高 host 视图」而不是「往 Dock 里塞子视图」，因为后者在 iOS 17 上触摸会被远端键盘视图吃掉（本仓库 1.2.0 的提交记录里有这个修复）。
