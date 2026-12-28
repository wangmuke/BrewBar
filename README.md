# BrewBar

macOS 菜单栏工具,统一管理 Homebrew services 与自定义命令启动项的启动、停止、重启与日志查看。

## 功能

- 菜单栏图标(`server.rack`)下拉面板,列出所有 brew services
- 每个服务:状态点(绿=运行中 / 红=错误 / 灰=未启动)、名称、状态说明、root 标记
- 操作:启动 / 停止 / 重启 / 打开日志;root 服务自动通过系统授权弹窗提权
- 运行中的服务自动排在前面,其余按名称排序
- **自定义命令启动项**:底部工具栏 "+" 添加任意命令(名称 / 命令行 / 工作目录 / 退出后自动重启);
  进程由应用托管,停止 = SIGTERM → 3 秒后 SIGKILL;日志写入 `~/Library/Application Support/BrewBar/logs/`,
  右键菜单可编辑、删除;brew 缺失时自定义项仍可用
- 设置菜单:开机自动启动(登录项)、退出
- 完整状态覆盖:加载中、空列表、brew 缺失、命令失败、操作错误横幅

## 低内存与稳定设计

- **无常驻轮询**:只在面板打开或手动刷新时调用 `brew services list --json`,空闲时零 CPU / 零额外内存
- **LSUIElement**:纯菜单栏应用,不占 Dock,不抢焦点
- **命令超时保护**:所有外部进程带超时,超时自动终止,不会挂死
- **stdout / stderr 分离收集**:brew 的警告不会污染 JSON 解析
- **无状态执行器**:`BrewManager` 为 Sendable 结构体,适配 Swift 6 严格并发
- 实测空闲内存约 60 MB(SwiftUI 框架共享内存为主),长期后台运行稳定

## 构建与打包

```bash
# 仅构建
swift build -c release

# 完整打包(.app + 图标 + 签名 + DMG)
PYTHON=<python3 路径> bash scripts/package.sh
```

产物在 `dist/`:

- `BrewBar.app` — 应用包(Ad-Hoc 签名)
- `BrewBar-1.0.0.dmg` — 安装镜像,内含应用与 Applications 快捷方式

## 安装

1. 打开 `dist/BrewBar-1.0.0.dmg`,把 `BrewBar` 拖入 `Applications`
2. 首次打开:因未做公证,需在应用上右键 → 打开,或执行
   `xattr -dr com.apple.quarantine /Applications/BrewBar.app`
3. 菜单栏出现服务器机架图标,点击即可管理;在设置菜单中可开启开机自动启动

## 目录结构

```
Sources/BrewBar/
  BrewBar.swift           # App 入口(MenuBarExtra)
  BrewService.swift       # 服务模型与操作枚举
  BrewManager.swift       # brew 命令执行器(超时/提权/日志)
  ManagedItem.swift       # 统一启动项模型(brew / 自定义共用)
  ItemProvider.swift      # 数据源协议与 brew/自定义两个实现
  CustomCommandManager.swift # 自定义命令进程托管(actor:启停/自动重启/日志)
  CustomItemEditor.swift  # 添加/编辑自定义项的内嵌表单
  ServicesModel.swift     # 界面状态模型
  LoginItem.swift         # 登录项管理
  ServiceListView.swift   # 面板布局与状态页
  ServiceRow.swift        # 启动项行
scripts/
  make_icon.py            # 图标生成(Pillow)
  package.sh              # 一键打包 DMG
```
