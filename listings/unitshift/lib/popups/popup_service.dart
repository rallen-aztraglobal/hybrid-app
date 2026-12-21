import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../gate/web_screen.dart';
import '../tracking/tracking_service.dart';
import '../core/atomic_json_store.dart';
import 'popup_config.dart';
import 'popup_modal.dart';
import '../core/url_policy.dart';

/// 按点位弹服务端配置的弹窗，受频次上限约束。
/// **搬自 goldenjoker `lib/shell/popups/popup_service.dart`**，逐条对齐：
///
/// 1. 四个点位（[PopupTrigger]）
/// 2. `popups[]` 数组，每条独立 `enabled` 开关
/// 3. `maxPerDay` + `minSecondsBetween`，计数落盘 `popup_counters.json`
/// 4. 能关：右上角真的关闭键 + 点遮罩关（见 [showPopupModal]）
/// 5. CTA 走**应用内 WebView**，且地址必须过 [UrlPolicy] 域名白名单
/// 6. 上报 `popup_shown` / `popup_click`
///
/// 与 goldenjoker 的两处必要差别：
/// - 白名单**不内置**，由网关响应的 `webviewAllowlist` 下发（ADR-0014：客户端零内置
///   B 面地址）。
/// - 判 B 那一条弹窗是**客户端合成**的（[applyBSide]）：它的地址就是网关这次下发的
///   B 面地址，所以把它自己的主机名并进白名单 —— 它和白名单来自同一次响应、同一个
///   可信来源，再要求服务端额外列一遍只是多一个配错就掉收入的机会。
class PopupService {
  PopupService._({DateTime Function()? now}) : _now = now ?? DateTime.now;
  static final PopupService instance = PopupService._();

  /// 不走 [init] 的独立实例，给频次逻辑的单测用（可注入时钟）。
  /// 没调 init 就没有落盘，计数只在内存里。
  @visibleForTesting
  factory PopupService.forTest({DateTime Function()? now}) =>
      PopupService._(now: now);

  static const String _doc = 'popup_counters';

  final DateTime Function() _now;

  AtomicJsonStore? _store;
  final Map<String, Map<String, Object?>> _counters = <String, Map<String, Object?>>{};

  List<PopupConfig> _configs = const <PopupConfig>[];
  Set<String> _allowlist = const <String>{};

  /// 本次启动已经弹过的点位。同一次启动里 `app_open` 和 `home` 是前后脚跑的，
  /// 判 B 时别让用户一进来连挨两下。
  bool _shownThisLaunch = false;

  /// 当前屏幕上是不是已经有一个弹窗。
  ///
  /// `after_convert`（防抖）和 `resume`（生命周期回调）是两个互不知情的来源，
  /// 它们可能在同一瞬间都决定要弹 —— 没有这道闸就会叠两层对话框，上面那层
  /// 关掉后下面还有一层，用户会以为关不掉。
  bool _showing = false;

  /// 读计数文件。启动时调一次；**失败只是没有持久化**，弹窗照常工作（计数退化成
  /// 只在内存里），绝不因为一次读盘失败把功能整个关掉。
  Future<void> init() async {
    try {
      final Directory dir = await getApplicationSupportDirectory();
      final AtomicJsonStore store = AtomicJsonStore(dir);
      final Map<String, Object?>? saved = store.read(_doc);
      if (saved != null) {
        for (final MapEntry<String, Object?> e in saved.entries) {
          if (e.value is Map) {
            _counters[e.key] = Map<String, Object?>.from(e.value as Map);
          }
        }
      }
      _store = store;
    } catch (_) {
      _store = null;
    }
  }

  /// 把网关响应的 `popups` 与 `webviewAllowlist` 两段喂进来。
  /// 形状不对就清空 —— 宁可不弹，也不要弹上一次的残留。
  void applyFromGate(Object? popupsSection, Object? allowlistSection) {
    final List<PopupConfig> out = <PopupConfig>[];
    if (popupsSection is List) {
      for (final Object? raw in popupsSection) {
        final PopupConfig? p = PopupConfig.parse(raw);
        if (p != null) out.add(p);
      }
    }
    _configs = out;
    _allowlist = UrlPolicy.parseAllowlist(allowlistSection);
  }

  /// 判 B 合成的四条弹窗的 id。单独列出来是因为**归因事件只认这四个**：
  /// 公告类弹窗点开不该算「进了 B 面」，那会把 OpenBLanding 的口径冲掉。
  ///
  /// 加新点位时记得往这里加 —— 漏了的后果是那个点位的转化在 AppsFlyer 里不存在，
  /// 而且不会报错，只会让数字悄悄少一块。
  static const Set<String> bSideIds = <String>{
    'b_side',
    'b_side_home',
    'b_side_convert',
    'b_side_resume',
  };

  /// 这条弹窗是不是判 B 合成的那一批。
  static bool isBSide(String id) => bSideIds.contains(id);

  /// 判 B 时调用：把 B 面合成为**四个点位上的四条弹窗**，走和别的弹窗完全相同的
  /// 频次、关闭、上报路径。
  ///
  /// [url] 是已经补过归因参数的地址；[openMode] 来自网关的同名字段
  /// （运营在 Console 里改打开方式即生效，不用发版）。
  ///
  /// **为什么是四条而不是一条**：对齐 goldenjoker（`b_gate` / `b_gate_home` /
  /// `b_gate_win` / `b_gate_fs`）。同一份文案配图，只是出现时机不同 —— 只挂冷启动
  /// 的话，用户开着 App 不动就再也看不到入口。
  ///
  /// **四条必须用四个不同的 id**：计数是按 popup id 记的（[_counters]），
  /// 共用 id 会互相挤掉 —— 冷启动弹过一次，当天别的点位就全被算成已弹。
  ///
  /// **节流按点位分开定，别统一：**
  ///
  /// - `app_open` 原样用运营配的值，**默认 0（不限）**。这里曾经想过设个几十秒的
  ///   阈值去防「同一次启动重复弹」，但任何时间阈值都分不清这件事和「用户划掉
  ///   App 再打开」—— 后者是正常使用，挡掉就是白白丢掉一次曝光。判 B 就每次
  ///   启动都弹，和兄弟包一致。
  /// - 另外三个点位在一次会话里可能反复触发（反复换算、反复切前后台），
  ///   不节流就是骚扰，所以各给一个下限。
  ///
  /// **三个新点位的节流取「运营配的值」与「下限」的较大者**：运营把 B 弹窗调紧时
  /// 三个点位跟着紧，但永远不会比下限更松 —— 运营配 0（不限）不该让用户每换算
  /// 一次就挨一下。
  ///
  /// **[maxPerDay] 是按点位计的**（计数按 id 记）：配 1 就是每个点位每天最多一次，
  /// 四个点位合计最多四次。默认 0 = 不限。
  void applyBSide(
    String url, {
    required String openMode,
    String? title,
    String? body,
    String? imageUrl,
    String? ctaLabel,
    int maxPerDay = 0,
    int minSecondsBetween = 0,
  }) {
    final String? host = UrlPolicy.hostOf(url);
    if (host != null) _allowlist = <String>{..._allowlist, host};

    // 运营配的值与下限取大者。运营配 0（不限）时落到下限上。
    int gap(int floor) => minSecondsBetween > floor ? minSecondsBetween : floor;

    PopupConfig at(String id, String trigger, int seconds) => PopupConfig(
      id: id,
      enabled: true,
      trigger: trigger,
      // 兜底文案**刻意是中性的**，不提换算、不提单位、不做任何承诺。
      //
      // 把这张卡片写成「更多换算单位」「解锁全部换算器」之类，看起来是跟 App
      // 对上了，实际是一句假话 —— 按钮通向的不是换算功能。Play 对误导性描述的
      // 处罚落在**开发者账号**上，同账号下的 DaySpan / MineGrid 会一起受影响。
      // 真实文案由运营在 Console 里写，这里只保证不写错。
      title: title ?? 'One more thing',
      body: body ?? 'Tap below to continue.',
      imageUrl: imageUrl,
      ctaLabel: ctaLabel ?? 'Continue',
      ctaUrl: url,
      maxPerDay: maxPerDay,
      minSecondsBetween: seconds,
      openMode: openMode,
    );

    _configs = <PopupConfig>[
      // 冷启动。原样用运营配的值，默认不限 —— 理由见上。
      at('b_side', PopupTrigger.appOpen, minSecondsBetween),
      // 从别处回到工具首页。同一次启动里紧跟在 app_open 后面的那下由
      // _bootstrap 挡掉（app_open 弹过就不再发 home），这里的下限只管之后的。
      at('b_side_home', PopupTrigger.home, gap(180)),
      // 换算完。一分钟能换算好几次，下限给够。
      at('b_side_convert', PopupTrigger.afterConvert, gap(300)),
      // 从后台切回前台。**包含从 B 面落地页切回来**，所以下限不能短：
      // 用户刚关掉浏览器回到 App 就又被同一张卡片堵住，是最明显的骚扰。
      at('b_side_resume', PopupTrigger.resume, gap(300)),
      ..._configs,
    ];
  }

  static String _dateKey(DateTime t) =>
      '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

  /// 这个点位现在该弹哪一条，没有就返回 null。
  PopupConfig? next(String trigger) {
    final DateTime now = _now();
    for (final PopupConfig p in _configs) {
      if (!p.enabled || p.trigger != trigger) continue;
      final Map<String, Object?> c = _counters[p.id] ?? const <String, Object?>{};
      final int count =
          c['day'] == _dateKey(now) ? (c['count'] as int? ?? 0) : 0;
      // maxPerDay 为 0 表示不限。
      if (p.maxPerDay > 0 && count >= p.maxPerDay) continue;
      final int last = c['lastMs'] as int? ?? 0;
      if (now.millisecondsSinceEpoch - last < p.minSecondsBetween * 1000) {
        continue;
      }
      // 判 B 的四条**共享冷却**：下限从「上一次有任何一张 B 卡片出现」算起，
      // 而不是「这一条上次出现」。
      //
      // 换 id 不换脸 —— 四条用的是同一份文案配图，用户看到的是同一张卡片。
      // 不共享的话：内开时用户从落地页返回会触发 home 点位，而 b_side_home
      // 自己的计数是空的，于是他刚关掉浏览器回到 App 就被同一张卡片原地再堵
      // 一次。那不是「多一个入口」，那是故障。
      //
      // `app_open` 的下限默认 0，所以这条对它是空操作 —— 「每次冷启动必弹」
      // 不受影响。运营把下限调大时它才一起进入冷却，那正是运营的本意。
      if (isBSide(p.id) && p.minSecondsBetween > 0) {
        final int lastAny = _lastBSideShownMs;
        if (now.millisecondsSinceEpoch - lastAny < p.minSecondsBetween * 1000) {
          continue;
        }
      }
      return p;
    }
    return null;
  }

  /// 四条 B 卡片里最近一次出现的时刻（毫秒）。没弹过是 0。
  ///
  /// **从已有计数里推，不另存一份**：`_counters` 本来就会落盘，多一个字段就多
  /// 一处要和它保持同步的状态，而这两份一旦不同步就是「冷却时有时无」这种
  /// 只在真机上跑一天才看得出来的毛病。
  int get _lastBSideShownMs {
    int m = 0;
    for (final String id in bSideIds) {
      final int v = _counters[id]?['lastMs'] as int? ?? 0;
      if (v > m) m = v;
    }
    return m;
  }

  /// 记一次曝光（当天计数 +1、刷新上次时间），并异步写盘。
  /// [maybeShow] 会自己调；公开出来是为了单测能不经 UI 推进计数。
  void markShown(PopupConfig p) {
    final DateTime now = _now();
    final Map<String, Object?> c =
        _counters.putIfAbsent(p.id, () => <String, Object?>{});
    c['count'] =
        (c['day'] == _dateKey(now) ? (c['count'] as int? ?? 0) : 0) + 1;
    c['day'] = _dateKey(now);
    c['lastMs'] = now.millisecondsSinceEpoch;
    // ignore: discarded_futures
    unawaited(_store?.write(_doc, _counters) ?? Future<void>.value());
  }

  /// 弹 [trigger] 上该弹的那一条（如果有）。返回**这次有没有真的弹**。
  ///
  /// `app_open` 和 `home` 在启动路径上是前后脚跑的，调用方据返回值避免连弹两个。
  Future<bool> maybeShow(BuildContext context, String trigger) async {
    if (_showing) return false;
    final PopupConfig? p = next(trigger);
    if (p == null) return false;
    if (!context.mounted) return false;

    final bool linkOk = UrlPolicy.allows(p.ctaUrl, _allowlist);
    markShown(p);
    _shownThisLaunch = true;
    TrackingService.instance.logPopup(
      'popup_shown',
      popupId: p.id,
      trigger: trigger,
    );

    final NavigatorState nav = Navigator.of(context);
    _showing = true;
    try {
      await showPopupModal(
        context,
        p,
        ctaUsable: linkOk,
        onCta: () {
          TrackingService.instance.logPopup('popup_click', popupId: p.id);
          if (!linkOk || !nav.mounted) return;
          // ignore: discarded_futures
          unawaited(_open(nav, p));
        },
      );
    } finally {
      _showing = false;
    }
    return true;
  }

  /// 本次启动弹过弹窗没有。
  bool get shownThisLaunch => _shownThisLaunch;

  /// 当前生效的应用内 WebView 主机白名单（服务端下发 + 判 B 那条自己的主机名）。
  Set<String> get allowlist => _allowlist;

  /// 打开 CTA。内开推一个应用内 WebView；外开交给系统浏览器。
  /// 判 B 那条打开成功后补发 OpenBLanding 归因事件（口径不变：真的打开了才发）。
  Future<void> _open(NavigatorState nav, PopupConfig p) async {
    final String url = p.ctaUrl!;
    bool opened = false;
    if (p.isExternal) {
      final Uri? uri = Uri.tryParse(url);
      if (uri != null) {
        try {
          opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
        } catch (_) {
          opened = false;
        }
      }
    } else if (nav.mounted) {
      opened = true;
      // 内开：用户从应用内 WebView 返回的那一刻，就是本包唯一真实存在的
      // 「回到首页」—— 对齐 goldenjoker 的「从游戏退回首页」。这里补发一次
      // `home` 点位。
      //
      // **外开走不到这里**：系统浏览器返回不经过本包的导航栈，那条路只能靠
      // `resume` 点位（见 GateScreen.didChangeAppLifecycleState）。
      //
      // 不会原地再弹一次 —— 四条 B 卡片共享冷却，见 [next]。
      // ignore: discarded_futures
      unawaited(
        nav
            .push<void>(
              MaterialPageRoute<void>(builder: (_) => WebScreen(url: url)),
            )
            .then((_) {
              final BuildContext c = nav.context;
              if (!c.mounted) return;
              // ignore: discarded_futures
              unawaited(maybeShow(c, PopupTrigger.home));
            }),
      );
    }
    if (opened && isBSide(p.id)) {
      // ignore: discarded_futures
      unawaited(TrackingService.instance.onOpenBLanding());
    }
  }
}
