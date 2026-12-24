# EasySearch 模块与数据地图

瑞士军刀定位：多模块个人工具合集。不追求统一产品叙事，但横切能力归属必须清晰。

## 模块一览

| 模块 | Feature ID | 放置 | 本地存储 | 云同步 | 密钥 |
|------|------------|------|----------|--------|------|
| UT 记录 | uttracker | 主页卡片 | UserDefaults | 是 | — |
| 报销助手 | expense-assistant | 主页卡片 | UserDefaults | 是（月度 + 出差） | — |
| 隐藏空间 | hidden-space | 隐藏 | 收藏 UserDefaults | 是（收藏/播放点） | 会话 → Keychain |

## 横切能力

| 能力 | 所有者 | 说明 |
|------|--------|------|
| 云同步 | `Core/CloudSync/CloudSyncViewModel` | 登录、全量 sync、增量 mutation API |
| Keychain | `Core/Security/KeychainStore` | 通用 SecItem 封装 |
| 模块状态 | 各 `AppFeature.statusSummary()` | StatusCenter 汇总 |
| 隐藏隐私 | Dashboard 连点解锁 + 后台遮罩 | **非**加密保险箱 |

## 依赖方向（目标）

```
App → Core + Features
Features → Core
Core 不依赖具体 Feature Store（状态由 Feature 自报）
UT / 报销 / Hidden → CloudSyncViewModel（中性 API）
```

## 安全预期

- 隐藏空间：防旁窥，不是 Face ID 保险箱。
