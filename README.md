<div align="center">
<img src="docs/images/banner.jpg" alt="Personal Inventory" width="100%">

# Personal Inventory · 个人物品管理系统

**把家里的每一件东西，记在清楚的位置、分类和状态里。**

从一本书、一支笔到整个宿舍的物品，个人物品管理系统帮你把「有什么、在哪里、有多少、什么状态」一次理清。

[![Flutter](https://img.shields.io/badge/Flutter-3.47-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.13-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Windows](https://img.shields.io/badge/Windows-0078D6?logo=windows11&logoColor=white)]()
[![Android](https://img.shields.io/badge/Android-3DDC84?logo=android&logoColor=white)]()
[![SQLite](https://img.shields.io/badge/SQLite-003B57?logo=sqlite&logoColor=white)](https://www.sqlite.org)
[![Material 3](https://img.shields.io/badge/Material%203-757575?logo=materialdesign&logoColor=white)](https://m3.material.io)
[![License](https://img.shields.io/badge/License-Apache_2.0-blue.svg)](LICENSE)

</div>

---

## ✨ 为什么选择它

- 🏠 **本地优先**：数据保存在自己的电脑里，基于 SQLite，离线可用
- 🗂 **结构化管理**：位置树 × 分类树 × 多标签 × 可自定义状态，物品再多也有条理
- 🔎 **联想录入，少打字**：内置 3400+ 词条、17 个大类，边用边学你的物品名称
- 📊 **数据仪表盘**：总览、分类与状态分布、价值趋势、位置与标签排行、到期提醒
- 🎨 **个性化外观**：跟随系统 / 浅色 / 深色，搭配 5 套 Material 3 配色
- 📱 **手机远程访问**：Android 手机连接电脑，随时查看和操作电脑上的物品数据
- 💾 **数据自己掌握**：一键导出 JSON 备份，随时恢复

---

## 🖼️ 界面预览

| 物品管理 | 位置树 |
| --- | --- |
| <img src="docs/images/items.png" alt="物品管理" width="100%"> | <img src="docs/images/locations.png" alt="位置树" width="100%"> |
| **联想录入** | **统计仪表盘** |
| <img src="docs/images/suggest.png" alt="联想录入" width="100%"> | <img src="docs/images/dashboard.png" alt="统计仪表盘" width="100%"> |
| **设置与个性化** | **远程访问** |
| <img src="docs/images/settings.png" alt="设置与个性化" width="100%"> | 手机端填写电脑地址与访问令牌，直接使用电脑上的数据 |

---

## 🚀 快速开始

### 下载即用

| 平台 | 获取方式 | 使用说明 |
| --- | --- | --- |
| **Windows** | 从 [GitHub Releases](https://github.com/Banyan-leaf/my_inventory/releases) 下载 Windows 包 | 解压整个目录后双击 `my_inventory.exe`，无需安装 Flutter |
| **Android** | 从 [GitHub Releases](https://github.com/Banyan-leaf/my_inventory/releases) 下载 APK | 安装后可直接使用本地数据，也可连接电脑远程访问 |

> Windows 包需要解压后保持目录完整（不要只复制 exe）。
> 手机连接电脑：电脑端在「设置 → 远程访问」启用服务，手机端在「设置 → 远程访问」填写地址与访问令牌。

### 从源码运行

环境要求：

- Flutter 3.47+（Dart 3.13+）
- Windows：Visual Studio 2022+，勾选「使用 C++ 的桌面开发」
- Android：Android SDK 与 JDK 17

```powershell
flutter pub get
flutter analyze

# Windows 桌面端
flutter run -d windows
flutter build windows --release

# Android 手机端
flutter run -d <设备ID>
flutter build apk --release
```

构建产物：

- Windows：`build\windows\x64\runner\Release\my_inventory.exe`
- Android：`build\app\outputs\flutter-apk\app-release.apk`

---

## 📖 使用指南

### 1. 物品管理

- **列表视图**：物品按分类树分组展示，子分类可以折叠；顶部搜索框支持按物品名称或别名搜索
- **物品卡片**：显示物品名称、状态徽章、位置路径和彩色标签
- **新建 / 编辑物品**：点击右下角 `+` 新建；点击物品进入编辑。可填写：
  - 名称、别名（逗号分隔）、数量与单位
  - 分类、位置、状态、价格（CNY）
  - 购买日期、保修到期、过期日期
  - 备注、多个标签
- **快捷创建**：编辑页里可直接新建分类与标签，无需离开当前操作
- **多选批量操作**：右上角进入多选模式，可批量修改状态、批量修改分类、批量删除

默认提供 6 种物品状态：**在库、借出、维修、丢失、丢弃、耗尽**。

### 2. 位置管理

- **无限层级**：位置树可以按「家 → 宿舍 → 书桌 → 抽屉」自由嵌套
- **数量统计**：每个位置右侧显示该位置下（含所有子位置）的物品数量与本层数量
- **位置操作**：右下角 `+` 新增位置；点击位置查看其中的物品，并可对物品批量改状态、移动、删除
- **树的管理**：可新增子位置、重命名、删除；支持排序模式和批量移动、批量删除

### 3. 联想录入

- **快速联想**：输入关键词（如「灯」），从内置词库中匹配候选词
- **未录入词条**：点击即可直接创建为新物品
- **已录入词条**：点击弹出菜单，可查看已有物品、继续创建、管理关联
- **越用越顺手**：新建物品后可将其加入联想词库并归入大类；「学习提醒」可在设置中开关
- **词库管理**（右上角词库图标）：
  - 搜索、按大类筛选、按「全部 / 已录入 / 未录入」筛选
  - 新增、编辑、删除词条；多选批量改大类、批量删除
  - 导入 txt、导出 txt、导出为 Dart 源码
  - 按权重（命中次数）或按名称排序
  - 大类的新建、重命名、删除

### 4. 统计仪表盘

- **总览卡片**：物品总数、总价值（CNY）、借出中、即将到期
- **分类分布**：以饼图呈现各分类物品占比
- **状态分布**：以饼图呈现各状态物品占比
- **价值趋势**：按购买日期累计物品价值，展示折线趋势
- **位置分布**：按物品数量对位置排行
- **标签分布**：按挂载物品数量对标签排行
- **到期提醒**：汇总 30 天内到期的保修、过期物品，并单列已过期项

### 5. 设置与个性化

- **互动新手营**：首次启动在真实页面上完成物品录入、长按重命名、多选改状态；带移动箭头、目标挖空、自动完成检测。另有位置、联想、统计、设置四个可重玩章节
- **图文手册**：15 页系统说明，从基础概念到进阶用法
- **外观**：跟随系统、浅色、深色，重启后保持选择
- **皮肤**：琪露诺蓝（默认）、灵梦红、早苗绿、莎莎黄、姆Q紫
- **分类管理**：树形分类的新增、编辑名称与父分类、批量改父分类、批量删除
- **状态管理**：新增状态、修改名称与颜色、删除状态；删除时可把物品迁移到其他状态
- **标签管理**：新增、改名、改颜色、删除
- **学习提醒**：控制新建物品后是否弹出「加入词库」提示
- **导出到 JSON / 从 JSON 恢复**：完整备份与恢复所有业务数据

### 6. 手机远程访问

手机端与电脑端通过局域网或 Tailscale 互通，**数据始终保存在电脑上**。

1. 在电脑端打开「设置 → 远程访问」，开启「启用远程服务」（默认端口 `8787`）
2. 复制页面显示的**访问令牌**，以及与本机网络匹配的**本机地址**（如 `192.168.x.x` 或 Tailscale 地址）
3. 在手机端打开「设置 → 远程访问」，填写地址与令牌，点击**测试连接**
4. 保存后开启「使用电脑上的数据」，重启 App 生效
5. 若电脑首次弹出防火墙提示，请允许该应用访问网络

手机端的读写请求会转发到电脑端的 SQLite 并直接操作同一份数据；连接失败时会回退到手机本地数据库。

---

## 💾 数据与备份

| 数据 | 位置 |
| --- | --- |
| 数据库 | `文档目录/inventory.db` |
| 附件目录 | `文档目录/my_inventory_photos/` |
| 备份文件 | `文档目录/inventory_backup_*.json` |

在「设置」中点击**导出到 JSON** 会把全部业务表保存为一个带时间戳的备份文件；点击**从 JSON 恢复**会**覆盖当前所有数据**，恢复前请先备份。

---

## 🧱 技术栈与架构

- **UI**：Flutter 3 + Material 3，变量明暗主题（色相由种子色生成完整配色）
- **状态与数据**：SQLite（`sqflite` / `sqflite_common_ffi`），Riverpod，`shared_preferences`
- **图表**：`fl_chart`
- **远程访问**：基于 `dart:io` 的轻量 HTTP 服务与 SQL 代理客户端，请求头 `x-token` 鉴权
- **架构**：六边形（端口-适配器）架构 + 模块化单体，模块之间只通过 `PortRegistry` 通信

```text
lib/
├── app/         应用层（UI、跨模块用例、启动装配）
├── core/        基础设施（DI、数据库、主题、远程访问、刷新通知）
└── modules/     业务模块
    ├── item/ location/ category/ tag/ status/
    ├── suggestion/ stats/ backup/ attachment/ event/
    └── ...
```

更完整的目录、表结构与模块说明见 [STRUCTURE.md](STRUCTURE.md)。

---

## 📄 License

本项目采用 [Apache License 2.0](LICENSE) 开源。

Copyright (c) 2026 [Banyan-leaf](https://github.com/Banyan-leaf)
