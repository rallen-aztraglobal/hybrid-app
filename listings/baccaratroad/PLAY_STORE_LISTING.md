# Play 商店页文案 — Baccarat Road

逐字段照填。字数限制是 Play 的硬限制，改文案后记得重新数。

## 应用名称（上限 30）

```
Baccarat Road
```

## 简短说明（上限 80）

```
Free baccarat with play money. Learn the draw rules and read the road maps.
```

> 75 字符。**不要写成「win」「bet real」「jackpot」这类词** —— 本包是模拟赌博，
> 文案里任何暗示真钱或赢取奖品的措辞都会在审核时被当成真钱博彩处理。

## 完整说明（上限 4000）

```
Baccarat Road is a single-player baccarat game you can play offline, with chips
that are purely for practice.

THE CHIPS ARE NOT REAL MONEY
Chips in this app have no real-world value. They cannot be bought, sold,
exchanged, cashed out or won as a prize. There are no in-app purchases and no
wagering of any kind. If you run out, one tap resets you to 1,000 chips.

PLAY A HAND
Back Player, Banker or Tie, pick a chip, and deal. The app follows the standard
punto banco rules: aces count 1, tens and face cards count 0, and only the last
digit of a total is kept, so 7 + 8 is 5, not 15. The side closer to 9 wins.
Naturals, the player's third-card rule and the full banker third-card table are
all implemented exactly as they are dealt in a casino.

READ THE ROAD
Every result lands on the two score boards a real table keeps: the bead plate on
the left and the big road on the right. The big road grows down a column while
one side keeps winning and starts a new column when the other side takes over,
so streaks and choppy runs look the way they do on a casino display. Ties are
drawn as a green slash across the cell, with a number when the same cell ties
more than once. Learning to read these boards is the point of the app.

WHAT'S IN IT
- Full punto banco rules, including the complete third-card table
- Bead plate and big road, drawn the way casinos draw them
- Optional 5% commission on banker wins
- An eight-deck shoe with a visible remaining-cards meter
- Chip balance and shoe history saved on your device
- A rules screen that explains every drawing rule
- No account, no sign-in, no ads, no in-app purchases

FOR ADULTS
This app simulates a casino card game and is intended for players aged 18 and
over. It is a game of chance played with play money, and practising here does
not improve your chances in any real gambling activity.
```

## 其余字段

| 字段 | 值 |
| --- | --- |
| 应用或游戏 | **游戏** |
| 类别 | **Casino** |
| 标签 | Card, Casino, Casual |
| 联系邮箱 | `appaztra@outlook.com` |
| 电话 | 留空 |
| 网站 | 留空（本包不接 AdMob，不需要 app-ads.txt，故无需声明网站） |
| 隐私政策 | ✅ `https://velvet-marzipan-384786.netlify.app/` |

> 「网站」留空这件事对本包成立，但对接 AdMob 的那 4 个包不成立 ——
> app-ads.txt 必须放在商店页声明的域名下。见 [`docs/admin/16-ad-slots.md`](../../docs/admin/16-ad-slots.md)。

## 素材

全部在 `store/` 下，可直接上传：

| 文件 | 尺寸 |
| --- | --- |
| `store/icon-512.png` | 512×512 |
| `store/feature-graphic.png` | 1024×500，24 位无 alpha |
| `store/screenshot-1.png` | 1200×2400 —— 一局结算：手牌、BANKER WINS 铭牌、路单 |
| `store/screenshot-2.png` | 1200×2400 —— 规则页，首屏就是「Play money only」 |

第二张特意选规则页：**第一屏就写着筹码没有现实价值**，审核员翻截图时就能看到，
不用等他去读隐私政策。

## 文案里的红线

写新文案或翻译时，这几类词一个都不能出现：

- 真钱相关：`real money`、`cash`、`deposit`、`withdraw`、`payout`
- 奖品相关：`prize`、`win real`、`reward`（指现实奖励时）
- 诱导性：`jackpot`、`get rich`、`beat the house`
- 暗示技巧能转化为真实收益的说法

本包的立场是「模拟 + 教学」，文案越往这个方向写越安全。
