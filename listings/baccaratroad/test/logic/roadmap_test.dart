import 'package:baccaratroad5271/logic/baccarat.dart' show Outcome;
import 'package:baccaratroad5271/logic/roadmap.dart';
import 'package:flutter_test/flutter_test.dart';

const P = Outcome.player;
const B = Outcome.banker;
const T = Outcome.tie;

BigRoad road(List<Outcome> rs) {
  final r = BigRoad();
  for (final o in rs) {
    r.add(o);
  }
  return r;
}

/// 把大路画成文本，方便一眼看出形状。P/B 为结果，`.` 为空格。
String render(BigRoad r) {
  final lines = <String>[];
  for (var row = 0; row < kRoadRows; row++) {
    final sb = StringBuffer();
    for (var col = 0; col < r.columnCount; col++) {
      final c = r.cellAt(row, col);
      sb.write(c == null ? '.' : (c.outcome == P ? 'P' : 'B'));
    }
    lines.add(sb.toString());
  }
  return lines.join('\n');
}

void main() {
  group('珠盘路', () {
    test('逐列自上而下填', () {
      final b = beadPlate([P, B, T, P, B, B, P]);
      expect(b[0].row, 0);
      expect(b[0].col, 0);
      expect(b[5].row, 5);
      expect(b[5].col, 0);
      // 第 7 局换到下一列第 0 行
      expect(b[6].row, 0);
      expect(b[6].col, 1);
    });
    test('和局照样占一格', () {
      final b = beadPlate([T, T, T]);
      expect(b.length, 3);
      expect(b.every((c) => c.outcome == T), isTrue);
    });
    test('空输入得空列表', () => expect(beadPlate([]), isEmpty));
  });

  group('大路 —— 基本走向', () {
    test('第一局落在 (0,0)', () {
      final r = road([P]);
      expect(r.cells.single.row, 0);
      expect(r.cells.single.col, 0);
    });

    test('同边往下走', () {
      final r = road([B, B, B]);
      expect(render(r), 'B\nB\nB\n.\n.\n.');
    });

    test('换边另起一列，回到第 0 行', () {
      final r = road([B, B, P]);
      expect(render(r), 'BP\nB.\n..\n..\n..\n..');
    });

    test('来回换边 = 一行横排', () {
      final r = road([P, B, P, B, P]);
      expect(render(r), 'PBPBP\n.....\n.....\n.....\n.....\n.....');
      expect(r.columnCount, 5);
    });
  });

  group('大路 —— 和局不占新格', () {
    test('和局挂在上一格上，不新增格子', () {
      final r = road([P, T]);
      expect(r.cells.length, 1);
      expect(r.cells.single.ties, 1);
    });

    test('连续两次和局计数累加', () {
      final r = road([B, T, T]);
      expect(r.cells.length, 1);
      expect(r.cells.single.ties, 2);
    });

    test('和局不打断连续性：P T P 仍走同一列往下', () {
      final r = road([P, T, P]);
      expect(render(r), 'P\nP\n.\n.\n.\n.');
      expect(r.cells.first.ties, 1);
      expect(r.cells.last.ties, 0);
    });

    test('和局不触发换列：B T P 仍是换边另起一列', () {
      final r = road([B, T, P]);
      expect(render(r), 'BP\n..\n..\n..\n..\n..');
    });

    test('开局就是和局 —— 挂到第一格上', () {
      final r = road([T, T, P]);
      expect(r.cells.length, 1);
      expect(r.cells.single.outcome, P);
      expect(r.cells.single.ties, 2);
    });

    test('全是和局 —— 大路上一格都没有', () {
      final r = road([T, T, T]);
      expect(r.cells, isEmpty);
      expect(r.columnCount, 0);
    });
  });

  group('大路 —— 列满 6 行后拐弯向右（龙尾）', () {
    test('第 7 个同边结果拐向右，停在第 5 行', () {
      final r = road([P, P, P, P, P, P, P]);
      expect(render(r), 'P.\nP.\nP.\nP.\nP.\nPP');
      expect(r.cells.last.row, 5);
      expect(r.cells.last.col, 1);
    });

    test('龙尾继续向右延伸', () {
      final r = road(List.filled(9, B));
      // 9 个 B：第 0 列占满 6 个，余下 3 个沿第 5 行向右 → 共 4 列。
      expect(render(r), 'B...\nB...\nB...\nB...\nB...\nBBBB');
      expect(r.columnCount, 4);
      expect(r.cells.length, 9);
    });

    test('长龙后换边：新列从第 0 行开始', () {
      final r = road([...List.filled(8, P), B]);
      // 8 个 P：第 0 列 6 个 + 第 5 行向右 2 个；B 另起第 3 列
      expect(render(r), 'P..B\nP...\nP...\nP...\nP...\nPPP.');
    });
  });

  group('大路 —— 正下方被占时也要拐弯', () {
    test('下一列的下行被前一列龙尾挡住，于是向右', () {
      // P×6 占满第 0 列；B×1 起第 1 列第 0 行；再来 P×1 起第 2 列；
      // 然后 B 回到第 1 列往下 —— 这一段验证新列与龙尾互不覆盖。
      final r = road([P, P, P, P, P, P, B, P, B, B]);
      // 第 0 列 6 个 P；第 1 列 B；第 2 列 P；第 3 列 B B
      expect(render(r), 'PBPB\nP..B\nP...\nP...\nP...\nP...');
      // 没有任何两格落在同一位置
      final seen = <String>{};
      for (final c in r.cells) {
        expect(seen.add('${c.row},${c.col}'), isTrue,
            reason: '格子重叠于 (${c.row},${c.col})');
      }
    });

    test('任何牌序下格子都不会重叠（随机 400 局）', () {
      final rs = <Outcome>[];
      var seed = 12345;
      for (var i = 0; i < 400; i++) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        final v = seed % 100;
        rs.add(v < 46 ? B : (v < 92 ? P : T));
      }
      final r = road(rs);
      final seen = <String>{};
      for (final c in r.cells) {
        expect(seen.add('${c.row},${c.col}'), isTrue,
            reason: '格子重叠于 (${c.row},${c.col})');
        expect(c.row, inInclusiveRange(0, kRoadRows - 1));
      }
      // 大路格子数 = 非和局数
      expect(r.cells.length, rs.where((x) => x != T).length);
    });
  });

  group('统计', () {
    test('计数正确', () {
      final s = RoadStats.from([P, B, B, T, P, B]);
      expect(s.total, 6);
      expect(s.player, 2);
      expect(s.banker, 3);
      expect(s.tie, 1);
    });
    test('空输入全为 0', () {
      final s = RoadStats.from([]);
      expect(s.total, 0);
      expect(s.player, 0);
      expect(s.banker, 0);
      expect(s.tie, 0);
    });
  });
}
