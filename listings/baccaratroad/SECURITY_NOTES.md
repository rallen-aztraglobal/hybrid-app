# 安全注记 — Baccarat Road

## 不进 git 的东西

| 文件 | 为什么 |
| --- | --- |
| `android/baccaratroad5271.jks` | 上传密钥。泄露 = 别人能冒充本应用发版 |
| `android/key.properties` | 里面是 keystore 的两个密码 |
| `android/local.properties` | 本机 SDK 路径，含用户名 |

`.gitignore` 已覆盖这三条。**提交前确认一次**：

```bash
git status --porcelain | grep -E '\.jks|key\.properties|local\.properties'
# 应无输出
```

## google-services.json 必须裁剪

Firebase 下载的那份含项目里**全部**应用的 client 条目（目前 14 个 Android）。
直接放进包里，等于在这个 APK 里明写另外十几个上架包的包名 ——
任何人解压 APK 就能看出这些包同属一家。

各包使用互不相关的厂商命名空间（`havenbrook` / `northglade` / `vividnest`…）
正是为了避免这件事，一份没裁剪的 json 就把这层全废了。

当前状态：✅ 已裁剪，只留 `com.havenbrook.baccaratroad5271` 一条。

```bash
grep -o '"package_name": "[^"]*"' android/app/google-services.json | sort -u
# 只应出现本包一行
```

出包后还要再查一道（带阳性对照）：

```bash
unzip -p build/app/outputs/flutter-apk/app-release.apk \
  | grep -acE 'com\.northglade\.calcpad5170|com\.vividnest\.colorstack5821'   # 应为 0
unzip -p build/app/outputs/flutter-apk/app-release.apk \
  | grep -ac 'com.havenbrook.baccaratroad5271'                                # 应 > 0
```

**没有第二条阳性对照，第一条的 0 说明不了任何问题** —— 命令写错时也返回 0。

## 客户端不内置 B 面地址

ADR-0002。B 面地址只能来自服务端响应，代码里一个域名都没有。
推送里的 deeplink 也是**相对路径**，由服务端下发的基址拼出来；判 A 的设备没有基址，
点了什么也不会发生。

改 `lib/gate/` 或 `lib/push/` 时别破坏这条。

## Adjust token 不能跨包复用

复用会把这个包的安装与会话归到别的 App 上。本包是 `p39vhlrmc2kg`，查过全仓库唯一：

```bash
grep -rl 'p39vhlrmc2kg' --include=gate_config.dart ../
# 只应出现 baccaratroad 一个
```

## 本地存档里没有敏感信息

`chips_v1` / `history_v1` / `commission_v1` —— 一个整数、一串枚举、一个布尔。
没有账户、没有支付、没有任何可识别到个人的东西。

**这个包永远不该出现真钱相关的能力。** 一旦加了内购或任何支付，Play 对赌博类
应用的另一套审查就会触发，现在所有「play money only」的申报也全部作废。

## 权限

自身清单里只声明 `INTERNET`。合并清单里多出来的（`AD_ID`、install-referrer、
C2DM receive、`POST_NOTIFICATIONS`、`WAKE_LOCK`、`ACCESS_NETWORK_STATE`）
全部来自 SDK，不是我们加的。

没有相机、麦克风、定位、通讯录、存储权限。
