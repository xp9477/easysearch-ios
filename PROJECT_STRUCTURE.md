# Orbit iOS 文件结构

```text
easysearch-ios
├── EasySearch.xcodeproj
├── EasySearchFileProvider/          # 系统「文件」App 外置存储挂载扩展
├── EasySearchShare/                 # Share Extension → App Group 收件箱
├── EasySearchTests/
├── supabase/                        # 云端 schema 参考
└── EasySearch
    ├── App/
    │   └── EasySearchApp.swift      # 全屏 Bento 壳、模态设置路由、生命周期与依赖注入
    ├── Core/
    │   ├── Architecture/            # AppFeature、FeatureRegistry、FeatureStatusCenter
    │   ├── CloudSync/               # Coordinator、Supabase 后端、CloudSyncViewModel
    │   ├── Security/                # KeychainStore
    │   ├── Sharing/                 # Share inbox + ShareAction 协议
    │   └── UIComponents/            # Orbit 设计系统与动效物理内核
    ├── Features/
    │   ├── Dashboard/               # Orbit Bento 主页 + Hidden Space
    │   ├── UTTracker/               # UT 记录（可上云）
    │   ├── ExpenseAssistant/        # 报销助手（可上云）
    │   ├── QingLong/                # 青龙面板（profile 可上云，密钥存 Keychain）
    │   ├── WebDAV/                  # WebDAV / SMB 外置存储 + 分享入库动作
    │   ├── Utilities/               # 汇率换算
    │   └── Settings/                # 设置抽屉 + 云同步与软件更新
    ├── Resources/
    └── Assets.xcassets
```

## 分层约定

- **App**: 入口、生命周期、全局注入。
- **Core**: 横切能力（架构协议、云同步、Keychain、分享协议、UI 组件）。
- **Features**: 业务模块；`*Feature.swift` 声明入口与 `statusSummary()`。
- 新功能优先落到 `Features/<Name>/`；跨模块可复用能力放 Core。

## 云同步归属

- **唯一全量同步入口**: `CloudSyncViewModel`（`Core/CloudSync`）。
- 隐藏空间 / JavDB / 4KHD ViewModel **不得**再实现独立 full-sync；仅本地突变 + 可选单条 upsert。
- 当前集合：Jav 收藏/播放点、4KHD 相册/图、UT、青龙 profile。

## 状态中心

- `FeatureStatusCenter` 通过 `registry` 调用各 `AppFeature.statusSummary()`。
- 云端状态摘要仍由 StatusCenter 维护。

## 文档

- 数据与模块地图：`docs/architecture-module-map.md`
