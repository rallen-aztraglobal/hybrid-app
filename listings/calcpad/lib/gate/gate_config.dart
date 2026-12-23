import 'dart:io' show Platform;

/// AB 面网关的编译期配置。
///
/// 设计原则（对齐 docs/admin/09-listing.md 与 ADR-0014）：
/// - 这里**不含任何 B 面地址**。B 面 URL 由服务端在判定为 B 时下发，客户端从不内置，
///   审核方静态扫描包也扫不到线上域名。
/// - 这里能出现的只有「网关 API 的基址」——它只是一个返回 A/B 的接口，泄露它不等于泄露 B 面；
///   即便该 API 被封，客户端拿不到判定也只会**回退 A 面**（fail-closed），不影响审核安全。
/// - AF / Adjust 的 key 按 ADR-0013 的口径编译期烧录（非机密、随包分发、极少变）。留空/占位即该 SDK 不启用。
class GateConfig {
  GateConfig._();

  /// 本包在服务端 listing_app 里的 (platform, bundleId) 键。
  /// 本上架包**仅发 Android**（Google Play），故 Console 里只需建 android 一条；
  /// 保留 platform 分支是为了将来补 iOS 端时此文件无需改结构。
  static const String bundleId = 'com.northglade.calcpad5170';

  /// 网关 API 基址候选，按顺序尝试，任一返回即用。全部失败 → A 面。
  /// 与 colorstack / decktallypro 用同一个渠道中台基址（APK bootstrap.json 的 configUrl 即
  /// https://api.fortunegems-jackpot.online/api/app/config，故基址一致）。可再加候选抗封。
  static const List<String> _apiBases = <String>[
    'https://api.fortunegems-jackpot.online',
  ];

  /// 本机联调用的基址覆盖。**默认空字符串 = 什么都不变**，生产包走上面那张表。
  ///
  ///     flutter run --dart-define=GATE_API_BASE=http://10.0.2.2:8099
  ///
  /// 为什么要有这个：基址是编译期常量，以前想指到本机后台只能改这个文件，
  /// 改完很容易忘了改回去就打包发版。用 dart-define 则不碰源码，
  /// 不传就是生产值 —— 忘不掉。
  static const String _override = String.fromEnvironment('GATE_API_BASE');

  static List<String> get apiBases =>
      _override.isEmpty ? _apiBases : <String>[_override];

  /// 网关判定接口路径（与后端 routes 一致）。
  static const String gatePath = '/api/app/listing/gate';

  /// 设备 push token 注册接口路径（带 AB 面判定结果，用于「只推 B 面设备」）。
  static const String registerTokenPath = '/api/app/listing/register-token';

  /// 单次网关请求超时。宁短勿长：启动路径上不该为一个可失败即回退 A 面的判定长时间卡白屏。
  static const Duration requestTimeout = Duration(seconds: 6);

  /// 平台标识，随请求发给服务端。
  static String get platform => Platform.isIOS ? 'ios' : 'android';

  // —— AppsFlyer ——
  /// 账号级 devKey，与 colorstack / decktallypro 同一个 AF 账号，故直接复用。
  static String get appsFlyerDevKey => 'fXoKsKQwxPCRdhD8CD8q6F';

  /// AF appId：Android 为包名（恒有效）；iOS 为 App Store 数字 id（形如 id6740000000）。
  /// 本包仅发 Android，iOS 侧留占位 —— AF 会因此在 iOS 保持 no-op（见 tracking_service 的双重校验）。
  static String get appsFlyerAppId =>
      Platform.isIOS ? 'idTODO_AF_IOS_APPID' : bundleId;

  // —— Adjust（留空/占位 = 不启用）——
  /// 本包在 Adjust 后台的应用识别码（App Token）。Adjust 按 App 建，故**不能**复用
  /// colorstack(bytg13h7yubk) / decktallypro(sn947o53ym80) 的 token —— 复用会把本包的
  /// 安装与会话归到别的 App 上。
  /// Adjust 后台的 App 名为 `CalcPad`，Android 平台 `com.northglade.calcpad5170`
  /// （store google / google_play），reporting currency PHP、no_eea_users=true，
  /// 与 ColorStack 同口径。
  static String get adjustAppToken => 'g7gf649m26f4';

  /// 生产环境用 'production'，联调用 'sandbox'。
  static const String adjustEnvironment = 'production';

  /// 「进入 B 面」对应的 Adjust 事件 token（可留空，只发 AF 标准事件也可）。
  static String get adjustContentViewToken => '';

  /// B 面系统栏/安全区的填充色。对齐渠道壳 WebViewActivity.applyBrandSystemBars：
  /// 该处按 BuildConfig.BRAND 取色，`gp`(GameZone) 用 #1C1D27、`ap`/`bp` 等浅色站用
  /// `Color.WHITE`。
  ///
  /// 本包挂 **`ap` / `bp`（浅色站）**，故取白色。（2026-09-04 由 `gp` 改过来；
  /// 改前是 #1C1D27，即 `gp` 深色站的取值。）
  ///
  /// 注意：计算器本体是深色（`AppColors.background` = #121212），而 B 面是浅色站，
  /// 所以 A→B 切换时系统栏会由深转白，这是与 B 面站点保持一致的正确行为，不是 bug。
  /// `web_screen.dart` 的前景色按亮度自动反转（`_chromeIsLight`），无需另改。
  ///
  /// **若本包改回 gp（深色站），这里要同步改回 0xFF1C1D27 并重新打包。**
  static const int bSideChromeColor = 0xFFFFFFFF;

  /// 「外开进入 B 面」对应的 Adjust 事件 token（Adjust 后台 event `OpenBLanding`，非 unique
  /// event，故每次外开成功都计一次）。仅在 openMode=external 唤起外部浏览器成功后触发。
  ///
  /// 取自 Adjust 后台 App `CalcPad` 的 Events 页。与上面的 `adjustAppToken` 成对生效：
  /// `TrackingService.onOpenBLanding()` 要求两者都已配置才会发 Adjust 事件。
  static String get adjustOpenBLandingToken => 't3o4dk';
}
