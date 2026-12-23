# 给 Mac 端的补充说明：gridslide / pocketledger 剩下的三件事

针对 Mac 上提到的三项待办 —— `TODO_APPSTORE_APP_ID`（12 处）、`DEVELOPMENT_TEAM` 为空、
APNs `.p8` 未传。

**结论先说：第 1、2 件都是真待办，第 3 件已经做好了，不用再传。**

> 本文 2026-09-18 更正过一次：早先版本把第 2 件判成「误判、不用改」，那是错的，见 §2。

判断依据是 **decktallypro** —— 它是三个原生 iOS 包里唯一走完全程的，
剩下两个逐项与它对齐即可。下面所有数值都是从文件里实读的，不是回忆。

---

## 三个 iOS 包的现状

| 包 | Bundle ID | Adjust App Token | Firebase iOS App ID |
| --- | --- | --- | --- |
| **decktallypro** | `com.deck.tallypro` | `sn947o53ym80` | `1:609439342540:ios:5726929626b88787a98769` |
| gridslide | `com.fernvale.gridslide` | `4w8yd18jd0qo` | `1:609439342540:ios:068e2b62f6cd0639a98769` |
| pocketledger | `com.stillwater.pocketledger` | `zoavz0rdks1s` | `1:609439342540:ios:13df0abd70c61efaa98769` |

三个都已在 Firebase 注册、`GoogleService-Info.plist` 已就位、Adjust token 已回填。

---

## 第 1 件：`TODO_APPSTORE_APP_ID` —— 真待办

### 为什么会卡

AppsFlyer 在 iOS 上不用 Bundle ID 做标识，用的是 **App Store Connect 分配的纯数字
Apple ID**。这个数字只有建好 ASC 条目之后才存在，所以顺序是死的：

```
ASC 建 App 条目 → 拿到数字 ID → 回填 GateConfig.swift → AppsFlyer 才启用
```

Android 没有这个问题，因为 AppsFlyer 的 Android 标识就是包名本身。

### decktallypro 的样子（已完成）

```swift
// listings/decktallypro/DeckTallyPro/Gate/GateConfig.swift:30
static let appsFlyerAppleAppID = "6780248860"
```

gridslide 与 pocketledger 对应位置仍是：

```swift
static let appsFlyerAppleAppID = "TODO_APPSTORE_APP_ID"
```

### 占位符的实际效果

```swift
// TrackingService.swift
guard GateConfig.isConfigured(GateConfig.appsFlyerAppleAppID) else { return }
AppsFlyerLib.shared().initialize(devKey: ..., appId: GateConfig.appsFlyerAppleAppID)
```

占位符在 → 直接 `return`，**AppsFlyer 全链路 no-op**（不崩，只是不上报）。
这与 Android 侧「`TODO_` 前缀让 Adjust 跳过初始化」是同一套设计。

### 要做什么

1. 在 App Store Connect 给该包建 App 条目（Bundle ID 用上表的值）
2. 从条目里抄 **Apple ID**（纯数字，形如 `6780248860`）
3. 回填 `GateConfig.swift` 的 `appsFlyerAppleAppID`
4. 全仓库确认没跨包复用：

```bash
grep -rn 'appsFlyerAppleAppID' listings/*/*/Gate/GateConfig.swift
# 三个包必须是三个不同的数字
```

> **不要从截图读这个数字。** 从 ASC 页面的 DOM 或直接复制粘贴。
> Adjust 那边我把 `jmnqnzl3ury8` 从截图读成了 `jmnqnzl3urj8`（`y` 看成 `j`），
> 之后页面一直转圈，差点误判成浏览器卡死。

### 连带影响：App Privacy 要再改一次

回填之后 AppsFlyer **真的开始上报**，采集的数据变了，ASC 里的 App Privacy 申报表
必须跟着改 —— 至少要加上 Device ID（AppsFlyer 会取 IDFV / IDFA）与归因用途。

Android 侧同一批包的对应口径（可直接参照）：

| 数据类型 | 申报 |
| --- | --- |
| Device or other IDs | 收集 · **共享**给 AppsFlyer/Adjust · Analytics + Advertising · 必需 |
| App interactions | 收集 · 共享 · Analytics · 可选 |
| Approximate location | 收集 · 不共享 · Analytics + Advertising · 可选（归因 SDK 按 IP 推断国家）|
| 传输加密 | 是（全 HTTPS）|

**这是提交给 Apple 的声明，最终口径由运营定，不要自己拍板。**

---

## 第 2 件：`DEVELOPMENT_TEAM` —— 真待办，必须补

> **本节已于 2026-09-18 更正。** 早先版本称「decktallypro 也是空的，所以其余包是误判、
> 不用改」—— **那是错的**。当时我用 `grep -rh` 一次搜了三个文件，`-h` 压掉了文件名，
> 三个文件的输出看起来像同一个文件的内容。逐文件重查后结论相反。

逐个文件实读 `project.pbxproj`：

| 包 | `DEVELOPMENT_TEAM` | `DEVELOPMENT_TEAM[sdk=iphoneos*]` | `CODE_SIGN_STYLE` | 能归档吗 |
| --- | --- | --- | --- | --- |
| **decktallypro** | `""` | **`5UAWC9SA4T`** ✅ | **Manual** | 能（已上架过）|
| gridslide | `""` | **无** | Automatic | 否 |
| pocketledger | `""` | **无** | Automatic | 否 |

全仓库搜 `5UAWC9SA4T` 只在 decktallypro 一个文件里出现（2 处）。

decktallypro 另外还有两行 sdk 限定设置，其余两个包同样没有：

```
"CODE_SIGN_IDENTITY[sdk=iphoneos*]" = "iPhone Distribution";
"PROVISIONING_PROFILE_SPECIFIER[sdk=iphoneos*]" = DeckTallyPro_AppStore;
```

### 要按顺序做，不要只填团队 ID

**只把 `5UAWC9SA4T` 填进那个空值是不够的** —— 描述文件不存在照样归档不了。正确顺序：

1. Apple Developer 后台注册 **Explicit App ID**（用本包 Bundle ID，勾 **Push Notifications**）
2. 签发 **Distribution 证书**（团队已有就复用，别重复签）
3. 建 **App Store 描述文件**，记下它的名字
4. 才把这几行写进 `project.pbxproj`，照 decktallypro 的样子写
   （`DEVELOPMENT_TEAM[sdk=iphoneos*]` / `CODE_SIGN_IDENTITY[sdk=iphoneos*]` /
   `PROVISIONING_PROFILE_SPECIFIER[sdk=iphoneos*]`），并把 `CODE_SIGN_STYLE` 改成 `Manual`

第 1 步的 Push Notifications 一定要勾 —— 这些包都接了 FCM，App ID 没开这个能力，
推送在真机上不工作。

---

## 第 3 件：APNs `.p8` —— 已就位，不要再传

### 关键事实：这把密钥是团队级的，不是每包一把

decktallypro 的 `README_GATE.md:38` 原话：

> APNs Auth Key（.p8）传到 Firebase 项目的 Cloud Messaging（**一次覆盖两个 iOS App**）

所以只要 decktallypro 当初传过，同一个 Firebase 项目下的 gridslide 与 pocketledger
**不需要再传**。

### 项目是同一个 —— 已核实

文档里写的是 `hybrid-listings`，Android 侧写的是 `hybrid-listings-51660`，
名字对不上容易让人以为是两个项目。实读三个 `GoogleService-Info.plist`：

```
PROJECT_ID     = hybrid-listings-51660   （三个 iOS 包全部一致）
GCM_SENDER_ID  = 609439342540
```

与 Android 侧 `google-services.json` 的 `project_id` / `project_number` 完全相同。
**是同一个项目**，`hybrid-listings` 只是文档里的简写。

### 该怎么确认

打开 Firebase 控制台 → 项目 `hybrid-listings-51660` → 项目设置 → **Cloud Messaging**
→ 看 **APNs Authentication Key** 一栏：

**2026-09-18 已在控制台实读确认：Development / Production 各一条已就位**
（Key ID `XMH25ZSSVK`、Team ID `5UAWC9SA4T`，与 decktallypro `project.pbxproj` 里的
团队 ID 一致，两处互相印证）。

**所以这件事不用做了。** 新包直接可用，不需要再生成或上传任何 `.p8`。

> 传之前先看一眼，别重复生成 —— Apple 每个团队**最多只能有 2 把有效的 APNs 密钥**，
> 用完了要先撤销旧的。撤销会让正在用那把密钥的 App 推送立刻中断。

### 另外两步（每个包各自做，Xcode 里）

1. Signing & Capabilities → 加 **Push Notifications**
2. Signing & Capabilities → 加 **Background Modes → Remote notifications**

decktallypro 的 `README_GATE.md:36-37` 记的就是这两步。

---

## 安全红线

- **不要输入任何密码、不要注册账号**（ASC、Apple Developer 都不要）
- **不要接受任何法律条款**（Apple Developer Agreement、App Privacy 提交等）
- `.p8` / `.p12` / `.mobileprovision` / `.cer` **绝不进 git**

最后一条我已经实测过：三个 iOS 包各造了 4 个假文件让 git 自己判，
`.p8`/`.p12`/`.mobileprovision`/`.cer` 全部被 `.gitignore` 挡住
（规则在 `listings/<包>/.gitignore:14: *.p8`）。
全分支历史里也没有任何这类文件被提交过。

**但 `.gitignore` 只对未跟踪文件有效** —— 如果你把 `.p8` 放进包目录后
`git add` 时用了 `-f`，照样会进去。不要用 `-f`。

---

## 做完请汇报

1. 两个包各自拿到的 **Apple ID 数字**
2. 每个包的 **App ID / 证书 / 描述文件**是否建好，以及写进 `project.pbxproj` 的
   描述文件名与 `CODE_SIGN_STYLE` 实际值
4. App Privacy 是否已按 AppsFlyer 启用后的实际重新提交
5. 没做成的事明说，不要含糊
