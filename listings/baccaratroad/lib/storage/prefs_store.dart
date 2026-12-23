import 'package:shared_preferences/shared_preferences.dart';

import '../logic/baccarat.dart' show Outcome;

/// 本地存档。筹码余额与本靴的牌路，都只存在这台设备上。
///
/// **这些筹码没有任何现实价值**：不能购买、不能兑换、没有真钱奖品。
/// 所以这里存的就是一个整数和一串枚举，不涉及任何账户或支付概念。
/// 这条承诺写在商店描述和隐私政策里，这个类不应该增加与真钱相关的能力。
class PrefsStore {
  PrefsStore._();
  static final PrefsStore instance = PrefsStore._();

  static const String _kChips = 'chips_v1';
  static const String _kHistory = 'history_v1';
  static const String _kCommission = 'commission_v1';

  /// 初始筹码。「重置」也回到这个数。
  static const int startingChips = 1000;

  SharedPreferences? _prefs;
  Future<SharedPreferences> get _p async =>
      _prefs ??= await SharedPreferences.getInstance();

  Future<int> loadChips() async {
    try {
      return (await _p).getInt(_kChips) ?? startingChips;
    } catch (_) {
      return startingChips; // 存储不可用不该让游戏打不开
    }
  }

  Future<void> saveChips(int v) async {
    try {
      await (await _p).setInt(_kChips, v);
    } catch (_) {
      /* 存不上就算了 */
    }
  }

  /// 牌路用单字符串存：P/B/T。比 JSON 省，也不会因为字段改名读不回来。
  Future<List<Outcome>> loadHistory() async {
    try {
      final s = (await _p).getString(_kHistory) ?? '';
      return s.split('').map(_decode).whereType<Outcome>().toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistory(List<Outcome> h) async {
    try {
      // 只留最近 200 局：路单画不下更多，存着也没用。
      final tail = h.length > 200 ? h.sublist(h.length - 200) : h;
      await (await _p).setString(_kHistory, tail.map(_encode).join());
    } catch (_) {
      /* 同上 */
    }
  }

  Future<bool> loadCommission() async {
    try {
      return (await _p).getBool(_kCommission) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> saveCommission(bool v) async {
    try {
      await (await _p).setBool(_kCommission, v);
    } catch (_) {
      /* 同上 */
    }
  }

  static String _encode(Outcome o) => switch (o) {
    Outcome.player => 'P',
    Outcome.banker => 'B',
    Outcome.tie => 'T',
  };

  static Outcome? _decode(String c) => switch (c) {
    'P' => Outcome.player,
    'B' => Outcome.banker,
    'T' => Outcome.tie,
    _ => null, // 读到脏数据就丢掉这一局，不要整串失败
  };
}
