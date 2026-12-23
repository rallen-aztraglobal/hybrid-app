import 'dart:convert';
import 'dart:io';

/// App 私有目录下的 JSON 文档，**原子写**：先写 `name.json.tmp`、落盘、再 rename
/// 盖到 `name.json` 上。中途被杀进程只会留下旧的或新的那一份，绝不会留半份。
/// 同一文档的多次写入排队，保证落盘顺序。
///
/// 搬自 goldenjoker 的 `lib/data/atomic_json_store.dart`，行为一致。
/// 为什么不用 SharedPreferences：计数是一个整体（day / count / lastMs 三个字段要么
/// 一起更新要么都不更新），分成三个键去写，中途挂掉就会出现「day 变了 count 没清」
/// 这种既不是旧值也不是新值的状态，弹窗频次就失控了。
class AtomicJsonStore {
  AtomicJsonStore(this.dir) {
    dir.createSync(recursive: true);
  }

  final Directory dir;
  final Map<String, Future<void>> _queues = <String, Future<void>>{};

  File _file(String name) =>
      File('${dir.path}${Platform.pathSeparator}$name.json');

  /// 读一个文档。文件不在、读不动、或内容不是对象，一律返回 null（调用方退回默认值）。
  Map<String, Object?>? read(String name) {
    final f = _file(name);
    if (!f.existsSync()) return null;
    try {
      final v = jsonDecode(f.readAsStringSync());
      return v is Map<String, Object?> ? v : null;
    } catch (_) {
      return null;
    }
  }

  /// 所有排队中的写入都落盘后完成。测试用。
  Future<void> idle() => Future.wait(_queues.values.toList());

  Future<void> write(String name, Map<String, Object?> json) {
    final previous = _queues[name] ?? Future<void>.value();
    final next = previous.then((_) async {
      final f = _file(name);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(json), flush: true);
      await tmp.rename(f.path);
    });
    // 一次写失败不能卡住后面的写：队列里存吞掉异常的版本。
    _queues[name] = next.catchError((_) {});
    return next;
  }
}
