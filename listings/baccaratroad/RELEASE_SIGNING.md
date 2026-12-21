# 签名 — Baccarat Road

## 现状

| | |
| --- | --- |
| keystore | `android/baccaratroad5271.jks` |
| 配置 | `android/key.properties` |
| 别名 | `baccaratroad5271` |
| 证书 | `CN=Baccarat Road, OU=Mobile, O=Havenbrook, L=Unknown, ST=Unknown, C=US` |
| 有效期 | 2026-10-22 → 2054-03-09 |
| SHA-256 | `2F:1D:16:14:72:5B:06:29:96:61:7B:A8:20:3D:E4:FD:1D:7C:99:82:1E:75:A9:F3:C6:0A:43:D6:52:8D:D3:A1` |

两个文件**都不进 git**（`.gitignore` 已覆盖）。丢了就再也无法更新这个 App ——
Play 用上传密钥的指纹校验每一次更新，换一把等于换一个应用。

## 条件签名

`android/app/build.gradle.kts` 里是按文件存在与否决定的：

```kotlin
signingConfig =
    if (keystorePropertiesFile.exists()) signingConfigs.getByName("release")
    else signingConfigs.getByName("debug")
```

**所以构建成功不等于签对了。** 没有 `key.properties` 时它会安静地退回 debug 签名，
产物照样出得来，传到 Play 才报错。每次出包都要验。

## 验证

AAB 用 `jarsigner`：

```bash
jarsigner -verify build/app/outputs/bundle/release/app-release.aab
# 期望输出含 "jar verified"
```

APK 用 `apksigner`（现代 APK 只有 v2/v3 签名，没有 v1 的 JAR manifest，
`jarsigner` 会报 "no manifest" —— 那不是失败，是用错了工具）：

```bash
apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk
# 期望：Verified using v2 scheme: true
#       DN: CN=Baccarat Road, O=Havenbrook, ...
```

**要核对 DN**，不能只看 verified。debug 签名也能 verified，但 DN 是
`CN=Android Debug`。

## Windows 上的坑

`JAVA_HOME` 常指向 Android Studio 自带的 jbr，**那里面没有 `jarsigner` 和 `keytool`**。
用完整 JDK 的：

```bash
"/c/Program Files/Microsoft/jdk-17.0.19.10-hotspot/bin/jarsigner.exe" -verify <aab>
```

`apksigner` 在 Android SDK 的 build-tools 下：

```bash
ls /c/Users/User/AppData/Local/Android/Sdk/build-tools/*/apksigner.bat | tail -1
```

## versionCode

Play 要求每次上传的 versionCode 严格大于已传过的任何一个。改法是改
`pubspec.yaml` 的 `version: x.y.z+N` 里的 `N`，**然后必须重新编译** ——
它在编译期烧进产物，改不了现成的包。

查历史用过哪些号：

```bash
git log -p --all -- pubspec.yaml | grep '^+version:'
```

## 绝对不要

- 把 `.jks` / `key.properties` / `local.properties` 提交进 git
- 把 keystore 放进 DB、配置 API、对象存储或前端
- 为了「方便」换一把新 keystore 重新签已上架的包
