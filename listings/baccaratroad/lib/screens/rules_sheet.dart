import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// 规则与赔率页。
///
/// 除了当说明书用，它还有一个作用：把「这是模拟游戏、筹码没有价值」
/// 写在 App 里面，而不只是写在商店描述里。审核时这一页是最直接的佐证。
void showRulesSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppColors.surfaceHigh,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (_) => const _RulesSheet(),
  );
}

class _RulesSheet extends StatelessWidget {
  const _RulesSheet();

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      maxChildSize: 0.94,
      builder: (_, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const _H('Play money only'),
          const _P(
            'Chips in this app have no real-world value. They cannot be bought, '
            'sold, exchanged, cashed out or won as a prize. There are no in-app '
            'purchases. Resetting returns you to 1,000 chips.',
          ),
          const SizedBox(height: 18),
          const _H('How a hand is played'),
          const _P(
            'Player and Banker each get two cards. Aces count 1, cards 2–9 count '
            'their face value, and 10, J, Q and K count 0. A hand total is the sum '
            'of the cards with only the last digit kept — 7 + 8 is 5, not 15. '
            'The hand closer to 9 wins.',
          ),
          const SizedBox(height: 18),
          const _H('Natural'),
          const _P(
            'If either side totals 8 or 9 on the first two cards, neither side '
            'draws again and the hand is settled immediately.',
          ),
          const SizedBox(height: 18),
          const _H("Player's third card"),
          const _P('Player draws on 0–5 and stands on 6–7.'),
          const SizedBox(height: 18),
          const _H("Banker's third card"),
          const _P(
            'If Player stood, Banker simply draws on 0–5 and stands on 6–7. '
            'If Player drew, Banker looks at that third card:',
          ),
          const SizedBox(height: 10),
          const _Table(),
          const SizedBox(height: 18),
          const _H('Payouts'),
          const _Pay('Player', '1 : 1'),
          const _Pay('Banker', '1 : 1, less 5% commission'),
          const _Pay('Tie', '8 : 1'),
          const _P(
            'When the hand is a tie, Player and Banker bets are returned rather '
            'than lost.',
          ),
          const SizedBox(height: 18),
          const _H('The road'),
          const _P(
            'The left block is the bead plate: one dot per hand, filled top to '
            'bottom. The right block is the big road: a new column starts when the '
            'winning side changes, and the column continues downwards while the '
            'same side keeps winning. A column holds six marks; after that it '
            'turns and runs to the right. Ties do not take a new cell — they are '
            'drawn as a green stroke across the mark already there.',
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _H extends StatelessWidget {
  const _H(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: AppColors.gold,
      ),
    ),
  );
}

class _P extends StatelessWidget {
  const _P(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 13.5,
      height: 1.5,
      color: AppColors.primaryText,
    ),
  );
}

class _Pay extends StatelessWidget {
  const _Pay(this.label, this.odds);
  final String label;
  final String odds;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13.5, color: AppColors.primaryText),
        ),
        Text(
          odds,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.mutedText,
          ),
        ),
      ],
    ),
  );
}

/// 庄家补牌表。和 `bankerDraws` 必须一致 —— 那边有 80 个穷举测试守着。
class _Table extends StatelessWidget {
  const _Table();

  static const List<List<String>> _rows = [
    ['0, 1, 2', 'always draws'],
    ['3', 'draws unless the card is 8'],
    ['4', 'draws on 2–7'],
    ['5', 'draws on 4–7'],
    ['6', 'draws on 6–7'],
    ['7', 'always stands'],
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Column(
        children: [
          for (final r in _rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(
                children: [
                  SizedBox(
                    width: 58,
                    child: Text(
                      r[0],
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.banker,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      r[1],
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.primaryText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
