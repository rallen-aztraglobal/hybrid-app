import 'package:shared_preferences/shared_preferences.dart';

/// 本地设置存档。只存「上次用的是哪个算式」这一个整数，不出设备。
///
/// 刻意不存输入过的数字 —— 那些可能是工资、报价、账单金额。
/// 用户退出再进来重新输入的代价，远小于把这些数字留在磁盘上的代价。
/// 这条承诺写在商店描述与隐私政策里（「The numbers you type are never saved」），
/// 所以这个类**不应该**增加保存输入值的能力。
class PrefsStore {
  PrefsStore._();
  static final PrefsStore instance = PrefsStore._();

  static const String _kMode = 'last_mode';

  SharedPreferences? _prefs;

  Future<SharedPreferences> get _p async =>
      _prefs ??= await SharedPreferences.getInstance();

  /// 读上次用的算式下标。越界或没存过都回 0（第一个算式）。
  Future<int> loadMode(int modeCount) async {
    try {
      final v = (await _p).getInt(_kMode) ?? 0;
      return (v >= 0 && v < modeCount) ? v : 0;
    } catch (_) {
      // 存储不可用不该让工具本体打不开。
      return 0;
    }
  }

  Future<void> saveMode(int index) async {
    try {
      await (await _p).setInt(_kMode, index);
    } catch (_) {
      // 存不上就算了，下次开还是默认那个。
    }
  }
}
