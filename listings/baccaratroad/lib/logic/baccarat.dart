/// 百家乐（Punto Banco）牌局核心。
///
/// 这里只做规则与结算，不碰 UI、不碰随机数以外的任何外部状态 ——
/// 发牌顺序由传入的牌靴决定，所以整套规则可以用固定牌序完全复现地测试。
///
/// **这个文件里真正容易写错的只有一处：庄家补牌表。**
/// 闲家规则两行就说完（0–5 补、6–7 停），庄家却要同时看自己的点数
/// 和闲家第三张牌的点数，一共三十几种组合。很多实现就是在这张表上错，
/// 而且错了不容易发现 —— 大多数牌局看起来仍然正常。
/// 所以 [bankerDraws] 写成一个纯函数，由测试逐格穷举。
library;

import 'dart:math';

/// 花色。只影响显示，不影响点数。
enum Suit { spades, hearts, diamonds, clubs }

/// 一张牌。[rank] 为 1(A) … 13(K)。
class Card {
  const Card(this.rank, this.suit);

  final int rank;
  final Suit suit;

  /// 百家乐点数：A 记 1，2–9 记面值，10/J/Q/K 一律记 **0**。
  int get points => rank >= 10 ? 0 : rank;

  String get label {
    const names = {1: 'A', 11: 'J', 12: 'Q', 13: 'K'};
    return names[rank] ?? '$rank';
  }

  @override
  String toString() => '$label${suit.name[0].toUpperCase()}';
}

/// 一手牌的点数：各牌点数之和**对 10 取模**。
/// 7 + 8 = 15 → 5，不是 15。
int handTotal(List<Card> cards) =>
    cards.fold<int>(0, (s, c) => s + c.points) % 10;

/// 前两张就是 8 或 9 —— 天牌，双方都不再补牌，直接结算。
bool isNatural(List<Card> firstTwo) {
  final t = handTotal(firstTwo);
  return t == 8 || t == 9;
}

/// 闲家补牌规则：0–5 补，6–7 停。（8–9 是天牌，不会走到这里。）
bool playerDraws(int playerTotal) => playerTotal <= 5;

/// 庄家补牌规则 —— 本文件的核心。
///
/// [bankerTotal] 庄家前两张的点数（0–7；8/9 是天牌不会到这里）。
/// [playerThird] 闲家第三张牌的**点数**（0–9）；闲家没补牌时传 null。
///
/// 规则分两种情况：
///
/// **闲家没补牌**（停在 6 或 7）—— 庄家按闲家同样的简单规则：0–5 补，6–7 停。
///
/// **闲家补了第三张** —— 庄家看自己点数与闲家那张牌：
///
/// | 庄家 | 闲家第三张是这些时补 |
/// | --- | --- |
/// | 0,1,2 | 一律补 |
/// | 3 | 除 8 以外都补 |
/// | 4 | 2–7 |
/// | 5 | 4–7 |
/// | 6 | 6–7 |
/// | 7 | 一律停 |
bool bankerDraws(int bankerTotal, int? playerThird) {
  if (playerThird == null) return bankerTotal <= 5;

  switch (bankerTotal) {
    case 0:
    case 1:
    case 2:
      return true;
    case 3:
      return playerThird != 8;
    case 4:
      return playerThird >= 2 && playerThird <= 7;
    case 5:
      return playerThird >= 4 && playerThird <= 7;
    case 6:
      return playerThird == 6 || playerThird == 7;
    default: // 7（以及理论上不会出现的 8、9）
      return false;
  }
}

/// 下注区。
enum Bet { player, banker, tie }

/// 牌局结果。
enum Outcome { player, banker, tie }

/// 一局打完之后的全部信息。
class Round {
  const Round({
    required this.playerCards,
    required this.bankerCards,
    required this.outcome,
    required this.natural,
  });

  final List<Card> playerCards;
  final List<Card> bankerCards;
  final Outcome outcome;

  /// 是否以天牌结束（前两张 8/9）。路单上通常不单独标，但结算提示里会说。
  final bool natural;

  int get playerTotal => handTotal(playerCards);
  int get bankerTotal => handTotal(bankerCards);
}

/// 牌靴：多副牌叠在一起，发完到切牌位就重洗。
class Shoe {
  Shoe({this.decks = 8, Random? random}) : _random = random ?? Random() {
    reshuffle();
  }

  /// 牌靴里有几副牌。公开而非私有，是因为私有命名参数会让
  /// `Shoe(decks: 8)` 这样的调用在库外不可用。
  final int decks;
  final Random _random;
  final List<Card> _cards = [];

  /// 剩余张数。
  int get remaining => _cards.length;

  /// 低于这个张数就该重洗 —— 对应真实牌桌上的切牌张。
  int get cutCard => decks * 52 ~/ 8;

  bool get needsReshuffle => _cards.length <= cutCard;

  void reshuffle() {
    _cards.clear();
    for (var d = 0; d < decks; d++) {
      for (final s in Suit.values) {
        for (var r = 1; r <= 13; r++) {
          _cards.add(Card(r, s));
        }
      }
    }
    _cards.shuffle(_random);
  }

  Card draw() {
    if (_cards.isEmpty) reshuffle();
    return _cards.removeLast();
  }
}

/// 发一局。牌从 [shoe] 里取，顺序是闲、庄、闲、庄 —— 和真实牌桌一致。
Round dealRound(Shoe shoe) {
  final player = <Card>[shoe.draw()];
  final banker = <Card>[shoe.draw()];
  player.add(shoe.draw());
  banker.add(shoe.draw());

  final pNat = isNatural(player);
  final bNat = isNatural(banker);

  // 任一方天牌，双方都不补。
  if (!pNat && !bNat) {
    int? playerThird;
    if (playerDraws(handTotal(player))) {
      final c = shoe.draw();
      player.add(c);
      playerThird = c.points;
    }
    if (bankerDraws(handTotal(banker), playerThird)) {
      banker.add(shoe.draw());
    }
  }

  final pt = handTotal(player);
  final bt = handTotal(banker);
  final outcome = pt > bt
      ? Outcome.player
      : bt > pt
      ? Outcome.banker
      : Outcome.tie;

  return Round(
    playerCards: player,
    bankerCards: banker,
    outcome: outcome,
    natural: pNat || bNat,
  );
}

/// 结算一注，返回**净收益**（不含本金）。
///
/// - 押闲中：1:1
/// - 押庄中：1:1 再抽 5% 水（[commission] 为 false 时不抽）
/// - 押和中：8:1
/// - 开和局时，押庄/押闲**退本金**，净收益 0 —— 不是输掉。
double settle({
  required Bet bet,
  required Outcome outcome,
  required double stake,
  bool commission = true,
}) {
  if (outcome == Outcome.tie) {
    if (bet == Bet.tie) return stake * 8;
    return 0; // 庄闲注退回，不赢不输
  }
  if (bet == Bet.tie) return -stake;

  final won =
      (bet == Bet.player && outcome == Outcome.player) ||
      (bet == Bet.banker && outcome == Outcome.banker);
  if (!won) return -stake;

  if (bet == Bet.banker && commission) return stake * 0.95;
  return stake;
}
