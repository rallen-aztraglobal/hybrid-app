import 'package:baccaratroad5271/logic/baccarat.dart';
import 'package:flutter_test/flutter_test.dart';

/// 造一张指定点数的牌。点数 0 用 K（10/J/Q/K 都记 0）。
Card c(int points) => Card(points == 0 ? 13 : points, Suit.spades);

/// 固定牌序的假牌靴：按给定顺序发牌，让整局完全可复现。
///
/// 真实 [Shoe] 从**末尾**取牌，所以这里把序列倒过来放，
/// 保证 draw() 的顺序与传入顺序一致。
class _StackedShoe implements Shoe {
  _StackedShoe(List<Card> order) : _rest = order.reversed.toList();
  final List<Card> _rest;

  @override
  Card draw() => _rest.removeLast();

  @override
  int get remaining => _rest.length;
  @override
  int get decks => 1;
  @override
  int get cutCard => 0;
  @override
  bool get needsReshuffle => false;
  @override
  void reshuffle() {}
}

void main() {
  group('牌点：10/J/Q/K 记 0，A 记 1', () {
    test('A = 1', () => expect(Card(1, Suit.hearts).points, 1));
    test('9 = 9', () => expect(Card(9, Suit.hearts).points, 9));
    for (final r in [10, 11, 12, 13]) {
      test('$r 记 0', () => expect(Card(r, Suit.hearts).points, 0));
    }
  });

  group('手牌点数对 10 取模', () {
    test('7 + 8 = 5 不是 15', () => expect(handTotal([c(7), c(8)]), 5));
    test('K + K = 0', () => expect(handTotal([c(0), c(0)]), 0));
    test('9 + 9 + 9 = 7', () => expect(handTotal([c(9), c(9), c(9)]), 7));
    test('A + 2 = 3', () => expect(handTotal([c(1), c(2)]), 3));
    test('5 + 5 = 0', () => expect(handTotal([c(5), c(5)]), 0));
  });

  group('天牌', () {
    test('8 是天牌', () => expect(isNatural([c(5), c(3)]), isTrue));
    test('9 是天牌', () => expect(isNatural([c(4), c(5)]), isTrue));
    test('7 不是', () => expect(isNatural([c(3), c(4)]), isFalse));
    test('0 不是', () => expect(isNatural([c(0), c(0)]), isFalse));
  });

  group('闲家补牌：0–5 补，6–7 停', () {
    for (var t = 0; t <= 5; t++) {
      test('$t 补', () => expect(playerDraws(t), isTrue));
    }
    for (final t in [6, 7]) {
      test('$t 停', () => expect(playerDraws(t), isFalse));
    }
  });

  group('庄家补牌 —— 闲家没补牌时按 0–5 补', () {
    for (var t = 0; t <= 5; t++) {
      test('庄 $t 补', () => expect(bankerDraws(t, null), isTrue));
    }
    for (final t in [6, 7]) {
      test('庄 $t 停', () => expect(bankerDraws(t, null), isFalse));
    }
  });

  group('庄家补牌表 —— 逐格穷举（庄 0–7 × 闲三张 0–9，共 80 格）', () {
    // 真值表照赌场规则写死在测试里。实现若改动，这里必须同步改 ——
    // 这正是目的：规则不该被「顺手优化」掉。
    bool expected(int b, int p) {
      switch (b) {
        case 0:
        case 1:
        case 2:
          return true;
        case 3:
          return p != 8;
        case 4:
          return p >= 2 && p <= 7;
        case 5:
          return p >= 4 && p <= 7;
        case 6:
          return p == 6 || p == 7;
        default:
          return false;
      }
    }

    for (var b = 0; b <= 7; b++) {
      for (var p = 0; p <= 9; p++) {
        test('庄 $b / 闲三张 $p → ${expected(b, p) ? "补" : "停"}',
            () => expect(bankerDraws(b, p), expected(b, p)));
      }
    }
  });

  group('庄家补牌表的几个经典易错点', () {
    test('庄 3 遇闲三张 8 要停（唯一的例外）', () => expect(bankerDraws(3, 8), isFalse));
    test('庄 3 遇闲三张 9 仍要补', () => expect(bankerDraws(3, 9), isTrue));
    test('庄 4 遇闲三张 1 要停', () => expect(bankerDraws(4, 1), isFalse));
    test('庄 4 遇闲三张 8 要停', () => expect(bankerDraws(4, 8), isFalse));
    test('庄 5 遇闲三张 3 要停', () => expect(bankerDraws(5, 3), isFalse));
    test('庄 6 遇闲三张 5 要停', () => expect(bankerDraws(6, 5), isFalse));
    test('庄 6 遇闲三张 6 要补', () => expect(bankerDraws(6, 6), isTrue));
    test('庄 6 遇闲三张 8 要停', () => expect(bankerDraws(6, 8), isFalse));
  });

  group('整局：固定牌序复现', () {
    test('天牌即停，双方都不补', () {
      // 闲 4+5=9（天牌），庄 2+3=5 —— 庄虽然 5 点也不能补。
      final r = dealRound(_StackedShoe([c(4), c(2), c(5), c(3)]));
      expect(r.playerCards.length, 2);
      expect(r.bankerCards.length, 2);
      expect(r.playerTotal, 9);
      expect(r.bankerTotal, 5);
      expect(r.outcome, Outcome.player);
      expect(r.natural, isTrue);
    });

    test('闲补、庄按表补', () {
      // 闲 2+3=5 → 补；第五张给 6，闲变 1。
      // 庄 1+2=3，闲三张是 6（≠8）→ 补；第六张给 4，庄变 7。
      final r = dealRound(
          _StackedShoe([c(2), c(1), c(3), c(2), c(6), c(4)]));
      expect(r.playerCards.length, 3);
      expect(r.bankerCards.length, 3);
      expect(r.playerTotal, 1);
      expect(r.bankerTotal, 7);
      expect(r.outcome, Outcome.banker);
      expect(r.natural, isFalse);
    });

    test('闲停 6 点，庄 5 点按「无闲三张」规则补', () {
      // 闲 2+4=6 → 停。庄 2+3=5，闲没补 → 庄补；给 2，庄变 7。
      final r = dealRound(_StackedShoe([c(2), c(2), c(4), c(3), c(2)]));
      expect(r.playerCards.length, 2);
      expect(r.bankerCards.length, 3);
      expect(r.playerTotal, 6);
      expect(r.bankerTotal, 7);
      expect(r.outcome, Outcome.banker);
    });

    test('和局', () {
      // 闲 3+4=7 停，庄 5+2=7 停。
      final r = dealRound(_StackedShoe([c(3), c(5), c(4), c(2)]));
      expect(r.outcome, Outcome.tie);
      expect(r.playerTotal, 7);
      expect(r.bankerTotal, 7);
    });

    test('发牌顺序是 闲庄闲庄', () {
      // 双方都停牌的牌序，避免补牌把序列用光：
      // 闲 1+5=6 停，庄 5+2=7 停。第 1、3 张给闲，第 2、4 张给庄。
      final r = dealRound(_StackedShoe([c(1), c(5), c(5), c(2)]));
      expect(r.playerCards.map((x) => x.points), [1, 5]);
      expect(r.bankerCards.map((x) => x.points), [5, 2]);
      expect(r.playerTotal, 6);
      expect(r.bankerTotal, 7);
    });
  });

  group('结算', () {
    test('押闲中：1:1', () => expect(settle(bet: Bet.player, outcome: Outcome.player, stake: 100), 100));
    test('押庄中：抽水后 0.95', () => expect(settle(bet: Bet.banker, outcome: Outcome.banker, stake: 100), 95));
    test('押庄中且关闭抽水：1:1',
        () => expect(settle(bet: Bet.banker, outcome: Outcome.banker, stake: 100, commission: false), 100));
    test('押和中：8:1', () => expect(settle(bet: Bet.tie, outcome: Outcome.tie, stake: 100), 800));
    test('押错：输掉本金', () => expect(settle(bet: Bet.player, outcome: Outcome.banker, stake: 100), -100));

    test('开和局时押庄/押闲退本金，不是输掉', () {
      expect(settle(bet: Bet.player, outcome: Outcome.tie, stake: 100), 0);
      expect(settle(bet: Bet.banker, outcome: Outcome.tie, stake: 100), 0);
    });
    test('没开和却押和：输掉', () {
      expect(settle(bet: Bet.tie, outcome: Outcome.player, stake: 100), -100);
      expect(settle(bet: Bet.tie, outcome: Outcome.banker, stake: 100), -100);
    });
  });

  group('牌靴', () {
    test('8 副 = 416 张', () => expect(Shoe(decks: 8).remaining, 416));
    test('6 副 = 312 张', () => expect(Shoe(decks: 6).remaining, 312));
    test('每种牌张数正确：8 副里 A♠ 应有 8 张', () {
      final s = Shoe(decks: 8);
      var n = 0;
      for (var i = 0; i < 416; i++) {
        final x = s.draw();
        if (x.rank == 1 && x.suit == Suit.spades) n++;
      }
      expect(n, 8);
    });
    test('发到切牌张要提示重洗', () {
      final s = Shoe(decks: 8);
      while (s.remaining > s.cutCard) {
        s.draw();
      }
      expect(s.needsReshuffle, isTrue);
    });
    test('牌发完了自动重洗，不会抛异常', () {
      final s = Shoe(decks: 1);
      for (var i = 0; i < 60; i++) {
        s.draw();
      }
      expect(s.remaining, greaterThan(0));
    });
  });
}
