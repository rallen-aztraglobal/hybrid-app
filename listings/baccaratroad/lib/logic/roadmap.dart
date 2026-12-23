/// 路单：珠盘路与大路。
///
/// 百家乐玩家真正盯着看的就是这两张图。做对了是这个包和那些
/// 「只记一串结果」的实现之间的区别。
///
/// **珠盘路**很简单：每一局占一格，自上而下、逐列往右填，一列 6 格。
/// 和局也占格。
///
/// **大路**是有讲究的那张，三条规则容易写错：
///
/// 1. **和局不占新格** —— 在上一格上做标记并计数，不另起一列、不往下走。
///    （很多实现把和局当成第三种颜色塞进去，那就不是大路了。）
/// 2. **换边另起一列**，从该列第 0 行开始。
/// 3. **同边往下走；走不动就拐弯向右**（俗称龙尾）。走不动有两种情形：
///    已经在第 5 行（一列只有 6 行），或正下方那格被前一列的龙尾占了。
///    拐弯后保持在**同一行**上持续向右找空格。
library;

import 'baccarat.dart' show Outcome;

/// 大路上的一格。
class RoadCell {
  RoadCell({required this.row, required this.col, required this.outcome});

  final int row;
  final int col;

  /// 只会是 player 或 banker —— 和局不单独占格。
  final Outcome outcome;

  /// 这一格上附带了几次和局。画图时在格子上划绿线并标数字。
  int ties = 0;

  @override
  String toString() =>
      '${outcome.name}@($row,$col)${ties > 0 ? "+${ties}T" : ""}';
}

/// 大路一列只有 6 行。
const int kRoadRows = 6;

/// 大路。把一串牌局结果喂进来，得到可以直接画的格子列表。
class BigRoad {
  final List<RoadCell> cells = [];

  /// 行列 → 格子，用于判断某格是否已被占用。
  final Map<int, Map<int, RoadCell>> _grid = {};

  /// 首个 player/banker 结果出现之前的和局数。它们会挂到第一格上。
  int _pendingTies = 0;

  RoadCell? _last;

  /// 已用到的最大列号（没有格子时为 -1）。
  int get _maxCol => cells.isEmpty
      ? -1
      : cells.map((c) => c.col).reduce((a, b) => a > b ? a : b);

  /// 需要画多少列。
  int get columnCount => _maxCol + 1;

  RoadCell? cellAt(int row, int col) => _grid[row]?[col];

  void _put(RoadCell c) {
    cells.add(c);
    (_grid[c.row] ??= {})[c.col] = c;
    _last = c;
  }

  /// 记一局结果。
  void add(Outcome o) {
    if (o == Outcome.tie) {
      if (_last == null) {
        // 还没有任何格子，先记着，等第一格出现再挂上去。
        _pendingTies++;
      } else {
        _last!.ties++;
      }
      return;
    }

    if (_last == null) {
      final c = RoadCell(row: 0, col: 0, outcome: o);
      c.ties = _pendingTies;
      _pendingTies = 0;
      _put(c);
      return;
    }

    if (o != _last!.outcome) {
      // 换边：另起一列，回到第 0 行。
      _put(RoadCell(row: 0, col: _maxCol + 1, outcome: o));
      return;
    }

    // 同边：先试往下。
    final downRow = _last!.row + 1;
    if (downRow < kRoadRows && cellAt(downRow, _last!.col) == null) {
      _put(RoadCell(row: downRow, col: _last!.col, outcome: o));
      return;
    }

    // 走不动 → 拐弯向右，保持同一行，一直找到空格为止。
    var col = _last!.col + 1;
    while (cellAt(_last!.row, col) != null) {
      col++;
    }
    _put(RoadCell(row: _last!.row, col: col, outcome: o));
  }
}

/// 珠盘路的一格。和局也占格，所以直接用 [Outcome]。
class BeadCell {
  const BeadCell(this.row, this.col, this.outcome);
  final int row;
  final int col;
  final Outcome outcome;
}

/// 珠盘路一列 6 格。
const int kBeadRows = 6;

/// 珠盘路：逐列自上而下填，填满一列换下一列。和局照样占格。
List<BeadCell> beadPlate(List<Outcome> results) {
  final out = <BeadCell>[];
  for (var i = 0; i < results.length; i++) {
    out.add(BeadCell(i % kBeadRows, i ~/ kBeadRows, results[i]));
  }
  return out;
}

/// 统计，用于界面上那一排数字。
class RoadStats {
  const RoadStats({
    required this.total,
    required this.player,
    required this.banker,
    required this.tie,
  });

  final int total;
  final int player;
  final int banker;
  final int tie;

  factory RoadStats.from(List<Outcome> results) => RoadStats(
    total: results.length,
    player: results.where((r) => r == Outcome.player).length,
    banker: results.where((r) => r == Outcome.banker).length,
    tie: results.where((r) => r == Outcome.tie).length,
  );
}
