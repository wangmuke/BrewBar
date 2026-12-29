<div align="center">

# BrewBar

macOS 菜单栏里的轻量控制台:一屏管理 Homebrew services 与自定义命令的启动、停止、重启与日志。

原生 SwiftUI · 零第三方依赖 · 空闲时几乎零开销

[![macOS](https://img.shields.io/badge/macOS-13%2B-black?logo=apple&logoColor=white)](#)
[![Swift](https://img.shields.io/badge/Swift-6-F05138?logo=swift&logoColor=white)](#)
[![第三方依赖](https://img.shields.io/badge/第三方依赖-0-brightgreen)](#)

<img src="assets/BrewBar.png" alt="BrewBar 面板" width="400">

</div>

## 特性

**服务管理**

- 列出所有 brew services,状态点一眼可读:绿 = 运行中(呼吸动效)/ 红 = 错误 / 灰 = 未启动
- 启动 / 停止 / 重启 / 打开日志;root 服务自动走系统授权弹窗提权
- 分组卡片展示:已固定 / Homebrew / 自定义,各带计数,运行中自动靠前

**自定义命令**

- 底部 `+` 添加任意命令:名称 / 命令行 / 工作目录 / 退出后自动重启 / 应用启动时自动运行
- 进程托管:SIGTERM → 3 秒后 SIGKILL 优雅停止;意外退出自动重启(最多 5 次)
- 日志落盘到 `~/Library/Application Support/BrewBar/logs/`,右键直接打开;可编辑、删除
- 自动补齐 PATH,Homebrew / 用户本地安装的工具(hugo、node 等)无需写绝对路径

**效率与可见性**

- 搜索胶囊 + 状态筛选 chips(全部 / 运行中 / 已停止 / 错误)
- 常用项右键固定置顶
- 顶部状态胶囊实时显示「运行中 / 错误」计数
- 服务出错、操作结果主动推送系统通知;菜单栏图标在出错时变为警示三角
- 面板打开期间可选 10 秒自动刷新,关闭后轮询立即停止

## 设计亮点

- **卡片分组 UI**:柔和圆角卡片 + 灰色分区标题 + 状态胶囊 + iOS 式开关,参考成熟 macOS 工具的原生风格
- **无常驻轮询**:只在面板打开或手动刷新时调用 `brew services list --json`,空闲时零 CPU / 零额外内存
- **LSUIElement**:纯菜单栏应用,不占 Dock、不抢焦点
- **命令超时保护**:所有外部进程带超时,超时自动终止,不会挂死
- **Swift 6 严格并发**:执行器与进程管理器均为 Sendable / actor,无数据竞争
- **实测空闲内存约 60 MB**(SwiftUI 框架共享内存为主),长期后台运行稳定

## 安装

1. 从 GitHub Releases 下载 `BrewBar-1.2.0.dmg`,把 `BrewBar` 拖入 `Applications`
2. 首次打开因未做公证,需在应用上右键 → 打开,或执行:
   `xattr -dr com.apple.quarantine /Applications/BrewBar.app`
3. 菜单栏出现机架图标,点击即可管理;设置中可开启开机自动启动

## 从源码构建

```bash
# 仅构建
swift build -c release

# 完整打包(.app + 图标 + 签名 + DMG)
PYTHON=<python3 路径> bash scripts/package.sh
```

产物在 `dist/`:`BrewBar.app` 与 `BrewBar-1.2.0.dmg`。

## 架构

所有启动项来源(brew / 自定义命令)统一抽象为 `ManagedItem` 模型,经 `ItemProvider` 协议接入,行 UI 与操作完全复用。新增数据源只需实现一个 provider,几乎零 UI 成本。

```
Sources/BrewBar/
  BrewBar.swift              # App 入口(MenuBarExtra)+ 自绘菜单栏图标
  Design.swift               # 设计常量与通用组件(卡片/磁贴)
  ManagedItem.swift          # 统一启动项模型
  ItemProvider.swift         # 数据源协议与 brew/自定义实现
  BrewManager.swift          # brew 命令执行器(超时/提权/日志)
  CustomCommandManager.swift # 自定义命令进程托管(actor,PATH 补齐)
  CustomItemEditor.swift     # 添加/编辑自定义项的内嵌表单
  ServicesModel.swift        # 界面状态模型
  ServiceListView.swift      # 面板布局:顶部栏/搜索筛选/分组卡片/设置/底部栏
  ServiceRow.swift           # 启动项行(呼吸动效/圆角悬停)
  LoginItem.swift            # 登录项管理
scripts/
  make_icon.py               # 图标生成(Pillow)
  package.sh                 # 一键打包 DMG
```