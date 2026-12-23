/// 每一个对外链接的唯一闸门（弹窗 CTA、自有广告落地页）。
///
/// 规则（对齐 goldenjoker `lib/shell/webview/url_policy.dart`）：
/// **只走 https、主机名必须在服务端下发的白名单里、默认拒绝。子域名要逐条列出**。
///
/// 白名单**不内置在客户端**，由网关响应的 `webviewAllowlist` 下发 —— 这是 ADR-0014
/// 的核心性质：反编译 APK 找不到任何 B 面地址。把白名单写死在这里等于把地址焊回包里，
/// 那条性质就没了。改这个文件的人请不要塞默认值进来。
abstract final class UrlPolicy {
  static bool allows(String? url, Set<String> allowlist) {
    if (url == null || allowlist.isEmpty) return false;
    final u = Uri.tryParse(url);
    if (u == null || u.scheme != 'https' || u.host.isEmpty) return false;
    // https://good.com@evil.com 这种把真主机藏在 userInfo 后面的写法，直接拒。
    if (u.userInfo.isNotEmpty) return false;
    return allowlist.contains(u.host.toLowerCase());
  }

  /// 从一条地址取出主机名（小写）。取不到返回 null。
  static String? hostOf(String? url) {
    if (url == null) return null;
    final u = Uri.tryParse(url);
    if (u == null || u.host.isEmpty) return null;
    return u.host.toLowerCase();
  }

  /// 把网关响应的 `webviewAllowlist` 解析成主机名集合。
  ///
  /// 放在这里是为了让弹窗和广告位**共用同一份解析**：两者的 CTA 过的是同一条
  /// 白名单，各解析一次就会各写错一次。形状不对的条目逐条丢掉，不是整份丢掉。
  static Set<String> parseAllowlist(Object? raw) {
    final Set<String> hosts = <String>{};
    if (raw is! List) return hosts;
    for (final Object? h in raw) {
      if (h is String && _hostPattern.hasMatch(h.toLowerCase())) {
        hosts.add(h.toLowerCase());
      }
    }
    return hosts;
  }

  /// 与服务端 `service.hostPattern` 同口径。
  static final RegExp _hostPattern = RegExp(r'^[a-z0-9.-]+$');
}
