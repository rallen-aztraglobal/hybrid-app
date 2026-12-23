import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:baccaratroad5271/ads/ad_placement.dart';
import 'package:baccaratroad5271/ads/ad_provider.dart';
import 'package:baccaratroad5271/ads/ad_service.dart';

/// 假广告网络：永远就绪，展示永远成功。只用来验 AdService 的判定，
/// 不碰真的 AdMob（测试环境没有插件）。
class _FakeProvider implements AdProvider {
  @override
  bool get ready => true;
  @override
  Future<void> init() async {}
  @override
  Future<bool> showInterstitial(String unitId) async => true;
  @override
  Future<bool> showRewarded(String unitId) async => true;
  @override
  Widget? banner(String unitId) => null;
  @override
  void preload(String unitId, {required bool rewarded}) {}
  @override
  bool loaded(String unitId, {required bool rewarded}) => true;
}

Map<String, Object?> placement(
  String id, {
  String source = 'provider',
  int everyNActions = 0,
  int minSecondsBetween = 0,
  int maxPerDay = 0,
  Map<String, Object?>? custom,
}) => <String, Object?>{
  'id': id,
  'source': source,
  if (everyNActions > 0) 'everyNActions': everyNActions,
  if (minSecondsBetween > 0) 'minSecondsBetween': minSecondsBetween,
  if (maxPerDay > 0) 'maxPerDay': maxPerDay,
  'custom': ?custom,
};

Future<AdService> serviceAt(DateTime Function() clock) async {
  final s = AdService.forTest(now: clock);
  await s.init(provider: _FakeProvider());
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('广告位 id 的回落', () {
    test('release 用配的值', () {
      expect(
        resolveUnit(
          format: 'banner',
          configured: 'ca-app-pub-1/2',
          release: true,
        ),
        'ca-app-pub-1/2',
      );
    });

    // 这条是和 goldenjoker 的关键差别：它要求 unit id 非空才投，而它自己的
    // 配置里全是空的 —— 结果那套管线在任何构建下都不出广告。
    test('debug 一律用测试 id，无视配的值', () {
      expect(
        resolveUnit(
          format: 'banner',
          configured: 'ca-app-pub-1/2',
          release: false,
        ),
        'ca-app-pub-3940256099942544/6300978111',
      );
      expect(
        resolveUnit(format: 'interstitial', configured: null, release: false),
        isNotNull,
      );
    });

    // release 下拿测试 id 去服务真实用户 = 白占一个位、一分钱不赚。
    test('release 没配就不投', () {
      expect(
        resolveUnit(format: 'banner', configured: null, release: true),
        isNull,
      );
      expect(
        resolveUnit(format: 'banner', configured: '', release: true),
        isNull,
      );
    });
  });

  group('配置解析', () {
    test('format 缺失时按 id 兜底', () {
      final list = AdPlacement.parseList([
        placement(AdPlacements.homeBanner),
        placement(AdPlacements.interstitialExit),
        placement(AdPlacements.rewardedContinue),
      ]);
      expect(list.map((p) => p.format), ['banner', 'interstitial', 'rewarded']);
    });

    test('不认识的 id 整条丢掉，不拖累其它位', () {
      final list = AdPlacement.parseList([
        placement('interstitial_game_exit'), // goldenjoker 的老命名
        placement(AdPlacements.homeBanner),
      ]);
      expect(list.length, 1);
      expect(list.first.id, AdPlacements.homeBanner);
    });

    test('同一个 id 重复只留第一条（频控按 id 记，重复会互相挤掉）', () {
      final list = AdPlacement.parseList([
        placement(AdPlacements.homeBanner, maxPerDay: 1),
        placement(AdPlacements.homeBanner, maxPerDay: 9),
      ]);
      expect(list.length, 1);
      expect(list.first.maxPerDay, 1);
    });

    test('自有素材位没素材就丢掉', () {
      expect(
        AdPlacement.parseList([
          placement(AdPlacements.interstitialExit, source: 'custom'),
        ]),
        isEmpty,
      );
    });

    test('自有素材要标题和正文都在', () {
      expect(AdCustomCreative.parse({'title': 'T'}), isNull);
      expect(AdCustomCreative.parse({'body': 'B'}), isNull);
      expect(AdCustomCreative.parse({'title': 'T', 'body': 'B'}), isNotNull);
    });

    test('素材图与落地地址只收 https', () {
      final c = AdCustomCreative.parse({
        'title': 'T',
        'body': 'B',
        'imageUrl': 'http://cdn.example.com/a.png',
        'ctaUrl': 'http://example.com/go',
        'ctaLabel': 'Go',
      })!;
      expect(c.imageUrl, isNull);
      expect(c.ctaUrl, isNull);
      // 没地址的按钮是个点不动的按钮，连文案一起丢。
      expect(c.ctaLabel, isNull);
    });

    test('跳过倒计时越界时回落成 5 秒', () {
      expect(
        AdCustomCreative.parse({
          'title': 'T',
          'body': 'B',
          'skipAfterSeconds': 99,
        })!.skipAfterSeconds,
        5,
      );
      expect(
        AdCustomCreative.parse({
          'title': 'T',
          'body': 'B',
          'skipAfterSeconds': 3,
        })!.skipAfterSeconds,
        3,
      );
    });
  });

  group('总开关', () {
    test('关着时一个位都不可投', () async {
      final s = await serviceAt(DateTime.now);
      s.applyFromGate(false, [placement(AdPlacements.homeBanner)], null);
      expect(s.enabled, isFalse);
      expect(s.available(AdPlacements.homeBanner), isFalse);
    });

    // 服务端在 adsEnabled=false 时本来就不下发 placements；客户端再查一次，
    // 开关漏传时仍然不投 —— fail-closed。
    test('开关为 true 但没下发位置时也不投', () async {
      final s = await serviceAt(DateTime.now);
      s.applyFromGate(true, null, null);
      expect(s.available(AdPlacements.homeBanner), isFalse);
    });
  });

  group('频控', () {
    test('每日上限用完就不投，跨天重置', () async {
      var now = DateTime(2026, 12, 15, 10);
      final s = await serviceAt(() => now);
      s.applyFromGate(true, [
        placement(AdPlacements.homeBanner, maxPerDay: 2),
      ], null);

      expect(s.available(AdPlacements.homeBanner), isTrue);
      s.debugMarkShown(AdPlacements.homeBanner);
      s.debugMarkShown(AdPlacements.homeBanner);
      expect(s.available(AdPlacements.homeBanner), isFalse);

      now = DateTime(2026, 12, 16, 10);
      expect(s.available(AdPlacements.homeBanner), isTrue);
    });

    test('maxPerDay 为 0 = 不限', () async {
      final now = DateTime(2026, 12, 15, 10);
      final s = await serviceAt(() => now);
      s.applyFromGate(true, [placement(AdPlacements.homeBanner)], null);
      for (var i = 0; i < 30; i++) {
        s.debugMarkShown(AdPlacements.homeBanner);
      }
      expect(s.available(AdPlacements.homeBanner), isTrue);
    });

    test('最小间隔没到就不投', () async {
      var now = DateTime(2026, 12, 15, 10);
      final s = await serviceAt(() => now);
      s.applyFromGate(true, [
        placement(AdPlacements.interstitialExit, minSecondsBetween: 60),
      ], null);

      s.debugMarkShown(AdPlacements.interstitialExit);
      now = now.add(const Duration(seconds: 59));
      expect(s.available(AdPlacements.interstitialExit), isFalse);
      now = now.add(const Duration(seconds: 2));
      expect(s.available(AdPlacements.interstitialExit), isTrue);
    });

    test('频控按位置分别记，互不影响', () async {
      final now = DateTime(2026, 12, 15, 10);
      final s = await serviceAt(() => now);
      s.applyFromGate(true, [
        placement(AdPlacements.homeBanner, maxPerDay: 1),
        placement(AdPlacements.interstitialExit, maxPerDay: 1),
      ], null);

      s.debugMarkShown(AdPlacements.homeBanner);
      expect(s.available(AdPlacements.homeBanner), isFalse);
      expect(s.available(AdPlacements.interstitialExit), isTrue);
    });
  });

  group('按次数触发', () {
    test('动作数不够不投，够了才投，投完归零', () async {
      final now = DateTime(2026, 12, 15, 10);
      final s = await serviceAt(() => now);
      s.applyFromGate(true, [
        placement(AdPlacements.interstitialPeriodic, everyNActions: 3),
      ], null);

      expect(s.available(AdPlacements.interstitialPeriodic), isFalse);
      s.countAction();
      s.countAction();
      expect(s.available(AdPlacements.interstitialPeriodic), isFalse);
      s.countAction();
      expect(s.available(AdPlacements.interstitialPeriodic), isTrue);

      s.debugMarkShown(AdPlacements.interstitialPeriodic);
      expect(s.available(AdPlacements.interstitialPeriodic), isFalse);
    });

    test('没设 everyNActions 的位不受动作数影响', () async {
      final now = DateTime(2026, 12, 15, 10);
      final s = await serviceAt(() => now);
      s.applyFromGate(true, [placement(AdPlacements.homeBanner)], null);
      expect(s.available(AdPlacements.homeBanner), isTrue);
    });
  });

  /// 自有素材横幅的解析口径 —— 和全屏位不一样，故意分开测。
  ///
  /// 横幅上画不下标题正文，所以不要求填；但没有图的横幅是个空白条，
  /// 占着界面底部什么都不显示，必须整条丢掉。
  group('自有素材横幅', () {
    Map<String, Object?> bannerPlacement(Map<String, Object?> custom) =>
        placement(AdPlacements.homeBanner, source: 'custom', custom: custom);

    test('没有图的自有横幅整条丢掉', () {
      final list = AdPlacement.parseList([
        bannerPlacement({'title': 'T', 'body': 'B'}),
      ]);
      expect(list, isEmpty);
    });

    test('只有图就够了，标题正文可以空', () {
      final list = AdPlacement.parseList([
        bannerPlacement({'imageUrl': 'https://cdn.example.com/b.png'}),
      ]);
      expect(list.length, 1);
      expect(list.first.custom!.imageUrl, 'https://cdn.example.com/b.png');
    });

    test('http 的图不收 —— 走明文得给整个 App 开 cleartext', () {
      final list = AdPlacement.parseList([
        bannerPlacement({'imageUrl': 'http://cdn.example.com/b.png'}),
      ]);
      expect(list, isEmpty);
    });

    test('高度没给或越界时回落到 50（AdMob 标准横幅）', () {
      for (final h in [null, 0, 23, 321]) {
        final list = AdPlacement.parseList([
          bannerPlacement({
            'imageUrl': 'https://cdn.example.com/b.png',
            'bannerHeight': ?h,
          }),
        ]);
        expect(list.first.custom!.bannerHeight, 50, reason: 'bannerHeight=$h');
      }
    });

    test('合理的高度照单全收', () {
      final list = AdPlacement.parseList([
        bannerPlacement({
          'imageUrl': 'https://cdn.example.com/b.png',
          'bannerHeight': 90,
        }),
      ]);
      expect(list.first.custom!.bannerHeight, 90);
    });

    // 全屏位反过来：没有标题正文就是一张没有上下文的图，整条丢掉。
    test('全屏自有素材仍然要标题正文', () {
      final list = AdPlacement.parseList([
        placement(
          AdPlacements.interstitialExit,
          source: 'custom',
          custom: {'imageUrl': 'https://cdn.example.com/a.png'},
        ),
      ]);
      expect(list, isEmpty);
    });
  });
}
