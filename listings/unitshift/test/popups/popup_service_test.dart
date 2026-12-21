import 'package:flutter_test/flutter_test.dart';
import 'package:unitshift/popups/popup_config.dart';
import 'package:unitshift/popups/popup_service.dart';
import 'package:unitshift/core/url_policy.dart';

/// 频次这套东西一旦算错，后果是「用户被反复弹」或「一次都不弹」，两头都要命，
/// 而且都只在真机上跑一天才看得出来。所以这里把判定逻辑单独钉死。
void main() {
  late DateTime clock;
  PopupService svc() => PopupService.forTest(now: () => clock);

  const Map<String, Object?> base = <String, Object?>{
    'id': 'p1',
    'enabled': true,
    'trigger': 'home',
    'title': 'T',
    'body': 'B',
  };

  setUp(() => clock = DateTime(2026, 12, 15, 10));

  group('频次上限', () {
    test('maxPerDay 用完当天就不再弹', () {
      final PopupService s = svc();
      s.applyFromGate(<Object?>[
        <String, Object?>{...base, 'frequencyCap': <String, Object?>{'maxPerDay': 2}},
      ], null);

      final PopupConfig? first = s.next('home');
      expect(first, isNotNull);
      s.markShown(first!);
      s.markShown(s.next('home')!);
      expect(s.next('home'), isNull, reason: '当天两次用完');
    });

    test('跨天自动清零', () {
      final PopupService s = svc();
      s.applyFromGate(<Object?>[
        <String, Object?>{...base, 'frequencyCap': <String, Object?>{'maxPerDay': 1}},
      ], null);
      s.markShown(s.next('home')!);
      expect(s.next('home'), isNull);

      clock = DateTime(2026, 12, 16, 0, 1);
      expect(s.next('home'), isNotNull, reason: '第二天应当重新放行');
    });

    test('maxPerDay = 0 表示不限', () {
      final PopupService s = svc();
      s.applyFromGate(<Object?>[
        <String, Object?>{...base, 'frequencyCap': <String, Object?>{'maxPerDay': 0}},
      ], null);
      for (int i = 0; i < 20; i++) {
        final PopupConfig? p = s.next('home');
        expect(p, isNotNull, reason: '第 $i 次仍应放行');
        s.markShown(p!);
      }
    });

    test('minSecondsBetween 没到就不弹，到了放行', () {
      final PopupService s = svc();
      s.applyFromGate(<Object?>[
        <String, Object?>{
          ...base,
          'frequencyCap': <String, Object?>{'maxPerDay': 0, 'minSecondsBetween': 60},
        },
      ], null);
      s.markShown(s.next('home')!);

      clock = clock.add(const Duration(seconds: 59));
      expect(s.next('home'), isNull);
      clock = clock.add(const Duration(seconds: 2));
      expect(s.next('home'), isNotNull);
    });
  });

  group('开关与点位', () {
    test('enabled=false 的不弹，且不影响同点位的下一条', () {
      final PopupService s = svc();
      s.applyFromGate(<Object?>[
        <String, Object?>{...base, 'id': 'off', 'enabled': false},
        <String, Object?>{...base, 'id': 'on'},
      ], null);
      expect(s.next('home')?.id, 'on');
    });

    test('只认自己点位上的', () {
      final PopupService s = svc();
      s.applyFromGate(<Object?>[base], null);
      expect(s.next('home'), isNotNull);
      for (final String t in <String>['app_open', 'after_convert', 'resume']) {
        expect(s.next(t), isNull, reason: t);
      }
    });

    test('频次是按 id 各算各的', () {
      final PopupService s = svc();
      s.applyFromGate(<Object?>[
        <String, Object?>{...base, 'id': 'a', 'frequencyCap': <String, Object?>{'maxPerDay': 1}},
        <String, Object?>{...base, 'id': 'b', 'frequencyCap': <String, Object?>{'maxPerDay': 1}},
      ], null);
      s.markShown(s.next('home')!); // a 用完
      expect(s.next('home')?.id, 'b');
    });
  });

  group('解析', () {
    test('缺字段、点位不认识的整条丢掉', () {
      expect(PopupConfig.parse(<String, Object?>{...base}..remove('title')), isNull);
      expect(PopupConfig.parse(<String, Object?>{...base, 'trigger': 'after_win'}), isNull);
      expect(PopupConfig.parse(<String, Object?>{...base, 'id': ''}), isNull);
      expect(PopupConfig.parse('不是对象'), isNull);
    });

    test('图片和 CTA 只认 https，http 当没给', () {
      final PopupConfig? p = PopupConfig.parse(<String, Object?>{
        ...base,
        'imageUrl': 'http://cdn.example.com/a.png',
        'ctaUrl': 'http://example.com/go',
      });
      expect(p, isNotNull);
      expect(p!.imageUrl, isNull);
      expect(p.ctaUrl, isNull);
    });

    test('openMode 只认 external，其余一律内开', () {
      PopupConfig? p(Object? v) =>
          PopupConfig.parse(<String, Object?>{...base, 'openMode': v});
      expect(p('external')!.isExternal, isTrue);
      expect(p('internal')!.isExternal, isFalse);
      expect(p('EXTERNAL')!.isExternal, isFalse);
      expect(p(null)!.isExternal, isFalse);
    });
  });

  group('域名白名单', () {
    const Set<String> allow = <String>{'promo.example.com'};

    test('默认拒绝：空名单什么都不放行', () {
      expect(UrlPolicy.allows('https://promo.example.com/x', const <String>{}), isFalse);
    });

    test('子域名不自动放行', () {
      expect(UrlPolicy.allows('https://a.promo.example.com/x', allow), isFalse);
      expect(UrlPolicy.allows('https://promo.example.com/x', allow), isTrue);
    });

    test('只认 https', () {
      expect(UrlPolicy.allows('http://promo.example.com/x', allow), isFalse);
    });

    test('userInfo 伪装主机名要拒掉', () {
      expect(
        UrlPolicy.allows('https://promo.example.com@evil.com/x', allow),
        isFalse,
      );
    });
  });

  group('判 B 那条', () {
    test('合成后挂在 app_open 上，默认不限频，自己的主机名进白名单', () {
      final PopupService s = svc();
      s.applyFromGate(null, null);
      s.applyBSide('https://b.example.com/?palcode=1', openMode: 'external');

      final PopupConfig? p = s.next('app_open');
      expect(p, isNotNull);
      expect(p!.id, 'b_side');
      expect(p.isExternal, isTrue);
      expect(p.maxPerDay, 0, reason: '默认不限：不能悄悄把每次启动都弹改成一天一次');
      // 地址来自本次响应，客户端把它自己的主机名并进白名单。
      expect(UrlPolicy.allows(p.ctaUrl, s.allowlist), isTrue);
    });

    test('运营配了上限就按上限来', () {
      final PopupService s = svc();
      s.applyBSide(
        'https://b.example.com/',
        openMode: 'internal',
        maxPerDay: 1,
      );
      s.markShown(s.next('app_open')!);
      expect(s.next('app_open'), isNull);
    });

    test('四个点位各有一条，id 互不相同', () {
      final PopupService s = svc();
      s.applyBSide('https://b.example.com/', openMode: 'external');

      final Map<String, String> got = <String, String>{
        for (final String t in <String>[
          'app_open',
          'home',
          'after_convert',
          'resume',
        ])
          t: s.next(t)!.id,
      };
      expect(got, <String, String>{
        'app_open': 'b_side',
        'home': 'b_side_home',
        'after_convert': 'b_side_convert',
        'resume': 'b_side_resume',
      });
      // 计数按 id 记：共用 id 会让一个点位弹过之后其余全被算成已弹。
      expect(got.values.toSet().length, 4, reason: '四条必须用四个不同的 id');
    });

    test('四条共享冷却：刚弹过一张，另外三个点位在下限内不弹', () {
      final PopupService s = svc();
      s.applyBSide('https://b.example.com/', openMode: 'external');
      s.markShown(s.next('app_open')!);

      // 换 id 不换脸：四条是同一张卡片，刚弹过就不该马上再来一次。
      expect(s.next('home'), isNull, reason: 'home 下限 180 秒');
      expect(s.next('after_convert'), isNull, reason: 'after_convert 下限 300 秒');
      expect(s.next('resume'), isNull, reason: 'resume 下限 300 秒');

      clock = clock.add(const Duration(seconds: 181));
      expect(s.next('home')?.id, 'b_side_home');
      expect(s.next('after_convert'), isNull, reason: '300 秒还没到');

      clock = clock.add(const Duration(seconds: 120));
      expect(s.next('after_convert')?.id, 'b_side_convert');
      expect(s.next('resume')?.id, 'b_side_resume');
    });

    test('冷却不挡 app_open：每次冷启动必弹这条不受影响', () {
      final PopupService s = svc();
      s.applyBSide('https://b.example.com/', openMode: 'external');
      s.markShown(s.next('resume')!);

      // app_open 的下限是 0，共享冷却对它是空操作。
      expect(s.next('app_open')?.id, 'b_side');
    });

    test('每日上限仍按点位各记各的', () {
      final PopupService s = svc();
      s.applyBSide('https://b.example.com/', openMode: 'external', maxPerDay: 1);
      s.markShown(s.next('app_open')!);
      expect(s.next('app_open'), isNull, reason: '这个点位今天用完了');

      // 冷却过去之后，别的点位还有各自的当日额度。
      clock = clock.add(const Duration(seconds: 301));
      expect(s.next('home')?.id, 'b_side_home');
      expect(s.next('after_convert')?.id, 'b_side_convert');
      expect(s.next('resume')?.id, 'b_side_resume');
    });

    test('公告类弹窗不进共享冷却', () {
      final PopupService s = svc();
      s.applyFromGate(<Object?>[
        <String, Object?>{...base, 'id': 'notice', 'trigger': 'resume'},
      ], null);
      s.applyBSide('https://b.example.com/', openMode: 'external');
      s.markShown(s.next('app_open')!);

      // b_side_resume 在冷却里，于是轮到服务端配的那条公告 —— 它不是 B 卡片，
      // 不该被 B 面的冷却连坐。
      expect(s.next('resume')?.id, 'notice');
    });

    test('三个新点位有节流下限，app_open 没有', () {
      final PopupService s = svc();
      s.applyBSide('https://b.example.com/', openMode: 'external');

      expect(
        s.next('app_open')!.minSecondsBetween,
        0,
        reason: '任何时间阈值都分不清「同一次启动重复弹」和「划掉再打开」',
      );
      expect(s.next('home')!.minSecondsBetween, 180);
      expect(s.next('after_convert')!.minSecondsBetween, 300);
      expect(s.next('resume')!.minSecondsBetween, 300);
    });

    test('运营把间隔调得更紧时，三个新点位跟着紧', () {
      final PopupService s = svc();
      s.applyBSide(
        'https://b.example.com/',
        openMode: 'external',
        minSecondsBetween: 600,
      );

      expect(s.next('app_open')!.minSecondsBetween, 600);
      expect(s.next('home')!.minSecondsBetween, 600);
      expect(s.next('after_convert')!.minSecondsBetween, 600);
      expect(s.next('resume')!.minSecondsBetween, 600);
    });

    test('节流下限真的会挡住第二次', () {
      final PopupService s = svc();
      s.applyBSide('https://b.example.com/', openMode: 'external');

      s.markShown(s.next('after_convert')!);
      clock = clock.add(const Duration(seconds: 299));
      expect(s.next('after_convert'), isNull);
      clock = clock.add(const Duration(seconds: 2));
      expect(s.next('after_convert')?.id, 'b_side_convert');
    });

    test('四条都算进 B 面归因，公告类弹窗不算', () {
      expect(PopupService.isBSide('b_side'), isTrue);
      expect(PopupService.isBSide('b_side_home'), isTrue);
      expect(PopupService.isBSide('b_side_convert'), isTrue);
      expect(PopupService.isBSide('b_side_resume'), isTrue);
      expect(PopupService.isBSide('privacy_2026_12'), isFalse);
    });
  });
}
