import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logic/percent.dart';
import '../storage/prefs_store.dart';
import '../theme/app_colors.dart';

/// 一种算式：标题、两个输入框的标签、以及怎么算。
class _Mode {
  const _Mode(this.title, this.labelA, this.labelB, this.compute, this.phrase);

  /// 选择条上显示的短标题。
  final String title;

  /// 两个输入框的标签。
  final String labelA;
  final String labelB;

  /// 算法。入参顺序与两个输入框一致。
  final PercentResult Function(double a, double b) compute;

  /// 结果上方的一句话，把算式用自然语言重述一遍 —— 这类工具最容易
  /// 「算对了但用户以为问的是另一个问题」。
  final String Function(String a, String b) phrase;
}

final List<_Mode> _modes = <_Mode>[
  _Mode(
    '求部分',
    'Percentage',
    'Of value',
    (a, b) => percentOf(a, b),
    (a, b) => '$a% of $b',
  ),
  _Mode(
    '求比例',
    'Value',
    'Of total',
    (a, b) => whatPercent(a, b),
    (a, b) => '$a is what % of $b',
  ),
  _Mode(
    '加减百分比',
    'Value',
    'Change %',
    (a, b) => applyChange(a, b),
    (a, b) => '$a changed by $b%',
  ),
  _Mode(
    '变化率',
    'From',
    'To',
    (a, b) => percentChange(a, b),
    (a, b) => 'change from $a to $b',
  ),
  _Mode(
    '反推原值',
    'Result',
    'Change %',
    (a, b) => originalBefore(a, b),
    (a, b) => 'was X, changed by $b%, now $a',
  ),
  _Mode(
    '求总数',
    'Part',
    'Is this %',
    (a, b) => wholeFromPart(a, b),
    (a, b) => '$a is $b% of X',
  ),
];

String _undefinedMessage(UndefinedReason r) {
  switch (r) {
    case UndefinedReason.zeroBase:
      return 'Nothing to compare against — the total is zero.';
    case UndefinedReason.zeroOrigin:
      return 'A change from zero has no percentage.';
    case UndefinedReason.totalLoss:
      return 'After a −100% change everything is zero, so the original cannot be worked out.';
    case UndefinedReason.zeroPercent:
      return 'Zero per cent matches any number.';
    case UndefinedReason.notFinite:
      return 'That number is too large to work with.';
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _mode = 0;

  /// 两个输入框的文本。自己维护而不是用 TextEditingController，
  /// 因为键盘是自建的 —— 见 [_Keypad]。
  final List<String> _input = <String>['', ''];

  /// 当前在编辑哪一个输入框。
  int _focus = 0;

  @override
  void initState() {
    super.initState();
    _restoreMode();
  }

  Future<void> _restoreMode() async {
    final m = await PrefsStore.instance.loadMode(_modes.length);
    if (!mounted) return;
    setState(() => _mode = m);
  }

  void _selectMode(int i) {
    setState(() {
      _mode = i;
      _focus = 0;
    });
    // ignore: discarded_futures
    PrefsStore.instance.saveMode(i);
  }

  double? _parse(String s) {
    if (s.isEmpty || s == '-' || s == '.' || s == '-.') return null;
    return double.tryParse(s);
  }

  PercentResult? get _result {
    final a = _parse(_input[0]);
    final b = _parse(_input[1]);
    if (a == null || b == null) return null;
    return _modes[_mode].compute(a, b);
  }

  void _key(String k) {
    setState(() {
      final cur = _input[_focus];
      switch (k) {
        case '⌫':
          if (cur.isNotEmpty) _input[_focus] = cur.substring(0, cur.length - 1);
        case 'C':
          _input[0] = '';
          _input[1] = '';
          _focus = 0;
        case '±':
          if (cur.startsWith('-')) {
            _input[_focus] = cur.substring(1);
          } else {
            _input[_focus] = '-$cur';
          }
        case '.':
          // 一个数字里只允许一个小数点。
          if (!cur.contains('.')) _input[_focus] = cur.isEmpty ? '0.' : '$cur.';
        default:
          // 位数上限：挡住离谱长度，避免 double 精度之外的输入制造假精确。
          if (cur.replaceAll(RegExp(r'[^0-9]'), '').length >= 12) return;
          // 去掉无意义的前导 0（"0" + "5" 应为 "5"，但 "0." + "5" 要保留）。
          if (cur == '0') {
            _input[_focus] = k;
          } else {
            _input[_focus] = cur + k;
          }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final mode = _modes[_mode];
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            _modeStrip(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Column(
                  children: [
                    _field(0, mode.labelA),
                    const SizedBox(height: 10),
                    _field(1, mode.labelB),
                    const SizedBox(height: 14),
                    _resultCard(mode),
                  ],
                ),
              ),
            ),
            _Keypad(onKey: _key),
          ],
        ),
      ),
    );
  }

  Widget _header() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
    child: Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: const Text(
            '%',
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 15,
            ),
          ),
        ),
        const SizedBox(width: 10),
        const Text(
          'PercentPad',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.primaryText,
          ),
        ),
      ],
    ),
  );

  Widget _modeStrip() => SizedBox(
    height: 42,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: _modes.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (_, i) {
        final on = i == _mode;
        return GestureDetector(
          onTap: () => _selectMode(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? AppColors.accent : AppColors.surface,
              borderRadius: BorderRadius.circular(21),
              border: Border.all(
                color: on ? AppColors.accent : AppColors.border,
              ),
            ),
            child: Text(
              _modes[i].title,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: on ? Colors.white : AppColors.mutedText,
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _field(int i, String label) {
    final on = _focus == i;
    final text = _input[i];
    return GestureDetector(
      onTap: () => setState(() => _focus = i),
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: on ? AppColors.accent : AppColors.border,
            width: on ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.mutedText,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              text.isEmpty ? '—' : text,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: text.isEmpty
                    ? AppColors.mutedText
                    : AppColors.primaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _resultCard(_Mode mode) {
    final r = _result;
    final isPercentOut = _mode == 1 || _mode == 3;

    late final Widget body;
    late final Color wash;

    if (r == null) {
      wash = AppColors.surface;
      body = const Text(
        'Enter both numbers',
        style: TextStyle(fontSize: 15, color: AppColors.mutedText),
      );
    } else if (!r.isDefined) {
      wash = AppColors.undefinedWash;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'No answer',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppColors.undefinedText,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _undefinedMessage(r.reason!),
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.35,
              color: AppColors.undefinedText,
            ),
          ),
        ],
      );
    } else {
      wash = AppColors.accentWash;
      final shown = formatNumber(r.value!);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isPercentOut ? '$shown%' : shown,
            style: const TextStyle(
              fontSize: 38,
              fontWeight: FontWeight.w800,
              height: 1.1,
              fontFeatures: [FontFeature.tabularFigures()],
              color: AppColors.accent,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            mode.phrase(
              _input[0].isEmpty ? '?' : _input[0],
              _input[1].isEmpty ? '?' : _input[1],
            ),
            style: const TextStyle(fontSize: 13, color: AppColors.mutedText),
          ),
        ],
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: wash,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: body,
    );
  }
}

/// 自建数字键盘。
///
/// 不用系统键盘的理由和 UnitShift 一样：系统键盘高度会随输入法变，
/// 布局跳来跳去；而且这里只需要数字，系统键盘还能输进字母和表情。
class _Keypad extends StatelessWidget {
  const _Keypad({required this.onKey});

  final void Function(String) onKey;

  static const List<List<String>> _rows = [
    ['7', '8', '9', 'C'],
    ['4', '5', '6', '⌫'],
    ['1', '2', '3', '±'],
    ['0', '.', '', ''],
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: const BoxDecoration(color: AppColors.backgroundTint),
      child: Column(
        children: [
          for (final row in _rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  for (final k in row)
                    Expanded(
                      child: k.isEmpty
                          ? const SizedBox(height: 54)
                          : Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              child: _key(k),
                            ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _key(String k) {
    final isFn = k == 'C' || k == '⌫' || k == '±';
    return Material(
      color: isFn ? AppColors.field : AppColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          HapticFeedback.selectionClick();
          onKey(k);
        },
        child: SizedBox(
          height: 54,
          child: Center(
            child: Text(
              k,
              style: TextStyle(
                fontSize: isFn ? 18 : 22,
                fontWeight: FontWeight.w600,
                color: isFn ? AppColors.accent : AppColors.primaryText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
