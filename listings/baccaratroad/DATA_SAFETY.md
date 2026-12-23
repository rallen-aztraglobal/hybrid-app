# Data safety 表单 — Baccarat Road

Play Console → App content → **Data safety**。口径与其余上架包**完全一致**
（这批包的申报要求一致，某个包填得不同才是问题）。

> **Data safety 没填完就提交 Production 会被系统自动驳回**，通常几分钟内，
> 通知中心里一条记录都没有。TileFit 当初就是这么被拒的。

## 总览

| 问题 | 答案 |
| --- | --- |
| 应用是否收集或分享任何用户数据 | **是** |
| 传输中是否加密 | **是**（全部走 HTTPS） |
| 用户能否请求删除数据 | **是** —— 卸载即删本地数据；服务器侧数据发邮件到 `appaztra@outlook.com` 申请 |
| 是否已通过独立安全审核 | 否 |

## 要勾的三类数据

### 1. Device or other IDs

| 字段 | 值 |
| --- | --- |
| 收集 | ✅ |
| 分享 | ✅ |
| 是否必需 | **Required**（用户无法关闭） |
| 用途 | Analytics · Advertising or marketing · Developer communications |

来自 AppsFlyer（Google Advertising ID、install referrer）、Adjust（Advertising ID）、
Firebase Cloud Messaging（推送 token、设备型号、系统版本）。

> 「分享」必须勾 —— 这些标识符确实发给了 AppsFlyer / Adjust / Google 三家处理方。
> 不勾就是漏报。

### 2. Approximate location

| 字段 | 值 |
| --- | --- |
| 收集 | ✅ |
| 分享 | ❌ |
| 是否必需 | Optional |
| 用途 | Analytics · Advertising or marketing |

App **没有任何定位权限**。勾这一项是因为服务端会用请求的 IP 判断国家（AB 面网关），
国家级定位在 Play 的口径里属于 approximate location。

> 这是保守申报。只判国家、不存进用户画像、不做更精细的定位 —— 但按 Play 的定义
> 仍要申报，所以勾上。

### 3. App interactions

| 字段 | 值 |
| --- | --- |
| 收集 | ✅ |
| 分享 | ✅ |
| 是否必需 | Optional |
| 用途 | Analytics |

App 打开、会话事件，由 AppsFlyer 和 Adjust 上报。

## 不勾的（逐条确认过）

姓名 · 邮箱 · 电话 · 地址 · 用户 ID · 照片 · 视频 · 音频 · 文件 ·
通讯录 · 日历 · 精确位置 · 健康 · **金融信息** · 消息 · 浏览历史 ·
已安装应用列表 · 搜索记录 · 崩溃日志 · 性能诊断 · 设备上的其他文件

**金融信息这一条对本包要特别确认：不勾。** 筹码是 play money，不涉及任何支付、
账户或真实资金，App 里没有内购也没有收款。

## 本地存的东西不算「收集」

| 键 | 内容 |
| --- | --- |
| `chips_v1` | 筹码余额（整数） |
| `history_v1` | 本靴的牌路结果 |
| `commission_v1` | 佣金开关 |

Play 的定义里，**只存在设备上、从不离开设备**的数据不算收集，所以不申报。
代码在 [`lib/storage/prefs_store.dart`](lib/storage/prefs_store.dart)。

> **加任何新的持久化内容，或让这些数据上传，都要回来改这份表** ——
> 同时改 `PRIVACY_POLICY.md` 和 `store/privacy-policy.html`。三处必须一致。

## 和隐私政策的对应关系

Data safety 填的每一项，隐私政策里都要有对应段落，反之亦然。审核会交叉比对：

| Data safety | 隐私政策里的段落 |
| --- | --- |
| Device or other IDs | Collected and shared with third parties |
| Approximate location | Network requests（IP → 国家） |
| App interactions | Collected and shared with third parties |
| 不收集的那一长串 | Not collected |
| 本地存储 | Stored only on your device |
