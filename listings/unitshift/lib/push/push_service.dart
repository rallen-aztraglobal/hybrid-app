import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../gate/b_side_url.dart';
import '../gate/gate_config.dart';

/// FCM 推送接入：初始化 Firebase、取 token、随「最近一次 AB 面判定结果」上报后端，
/// 并负责**收**消息（前台弹窗 / 点击跳转）。
///
/// 后端「上架包推送」强制只发 last_gate_mode='B' 的设备，故注册时必须带上本次判定的 mode，
/// 让服务端准确记录该设备属 A 还是 B 面（见 docs/admin/09-listing.md §6）。
///
/// 全程容错：推送不可用绝不能影响 App 启动或 A/B 呈现——所有失败吞掉即可。
class PushService {
  PushService._();
  static final PushService instance = PushService._();

  bool _firebaseReady = false;

  /// 本次启动的 AB 面判定结果。token 刷新时要用它补报，故存下来。
  String? _pendingGateMode;

  /// token 刷新订阅。只订阅一次，避免重复注册。
  StreamSubscription<String>? _refreshSub;

  /// Firebase 初始化的 Future。启动路径只「触发」它，真正需要 token 时才带超时地等。
  Future<void>? _initFuture;

  /// 在 main() 里尽早调用：触发 Firebase 初始化并**立即返回**。
  ///
  /// 故意不是 async —— 调用方 await 不到东西，也就没法把它挂在 runApp 之前。
  /// Firebase.initializeApp() 在缺 google-services.json 时会失败，正常是快速抛异常，
  /// 但它是过原生通道的调用，卡住的可能性不为零；一旦卡在 runApp 之前就是纯黑屏、
  /// App 完全打不开。推送再重要也不值得拿启动去赌，故改为后台跑。
  void initFirebase() {
    _initFuture ??= _initFirebase();
  }

  Future<void> _initFirebase() async {
    try {
      await Firebase.initializeApp();
      _firebaseReady = true;
      // 尽早订阅：别等网关判定（有 6s 超时），否则启动后那几秒内到的前台消息会丢。
      _listen();
    } catch (_) {
      _firebaseReady = false;
    }
  }

  /// 拿到 AB 面判定结果后调用：取 FCM token 并带 gateMode 上报后端。
  /// gateMode 传本次判定的 'A' / 'B'；[bUrl] 传判 B 时服务端下发的 B 面地址。
  Future<void> registerWithGateMode(String gateMode, {String? bUrl}) async {
    _pendingGateMode = gateMode;
    // 判 A 的设备不记 B 面基址 —— 推送里的相对路径就无从拼起，点了也跳不走。
    _bBase = gateMode == 'B' ? bUrl : null;
    // 判 A 基址到此就定了（没有）；判 B 还要等补上归因参数，见 updateBSideUrl。
    if (_bBase == null) _settleBase();
    // 带超时地等初始化收尾（main 里只触发未等待）。超时/失败都直接放弃推送。
    try {
      await _initFuture?.timeout(GateConfig.requestTimeout);
    } catch (_) {
      return;
    }
    if (!_firebaseReady) return;
    try {
      final messaging = FirebaseMessaging.instance;
      // iOS 需用户授权才发；Android 13+ 也需 POST_NOTIFICATIONS。拿不到授权仍尝试取 token。
      await messaging.requestPermission();

      // 对齐 decktallypro 的 MessagingDelegate.didReceiveRegistrationToken：token 首次就绪
      // 或轮换时补报一次。首启时 getToken() 可能赶在 token 生成之前返回 null，只报一次就会
      // 让这台设备在后端没有记录 —— 上架包推送只推 last_gate_mode='B' 的设备，漏登记等于收不到推送。
      _refreshSub ??= messaging.onTokenRefresh.listen((token) {
        final mode = _pendingGateMode;
        if (mode == null || token.isEmpty) return;
        // ignore: discarded_futures
        _report(token: token, gateMode: mode);
      }, onError: (_) {});

      // 订阅收消息。放在取 token 之前：这台设备登记成功与否，不该影响它能不能
      // 收到并展示消息 —— 两件事走的是同一条 FCM 通道，但没有依赖关系。
      _listen();

      final token = await messaging.getToken();
      if (token == null || token.isEmpty) return;
      await _report(token: token, gateMode: gateMode);
    } catch (_) {
      // 忽略：推送注册失败不影响 App。
    }
  }

  /// POST /api/app/listing/register-token，逐个候选基址尝试。
  Future<void> _report({
    required String token,
    required String gateMode,
  }) async {
    final body = jsonEncode(<String, String>{
      'platform': GateConfig.platform,
      'bundleId': GateConfig.bundleId,
      'deviceToken': token,
      'gateMode': gateMode,
      'model': Platform.operatingSystemVersion,
    });
    for (final base in GateConfig.apiBases) {
      final uri = Uri.tryParse('$base${GateConfig.registerTokenPath}');
      if (uri == null) continue;
      final client = HttpClient()
        ..connectionTimeout = GateConfig.requestTimeout;
      try {
        final req = await client
            .postUrl(uri)
            .timeout(GateConfig.requestTimeout);
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(body));
        final resp = await req.close().timeout(GateConfig.requestTimeout);
        await resp.drain<void>();
        if (resp.statusCode == HttpStatus.ok) return; // 成功即止
      } on Object {
        // 试下一个候选基址。
      } finally {
        client.close(force: true);
      }
    }
  }

  // ——————————————— 收消息：前台弹窗 + 点击跳转 ———————————————
  //
  // 这个类原先只做「注册」：拿 token 报给后端就不管了。后果是推送只有一半能用 ——
  // App 在后台时托盘里能看到（那层是系统画的，不需要代码），但**前台收到什么都
  // 不显示**（Android 直接丢弃前台消息，iOS 不实现 delegate 也不展示），用户点
  // 通知进来也只是冷启到首页，带不了任何落地地址。
  //
  // 补齐的方式刻意选了最轻的一条：不引 flutter_local_notifications（15 个包各加
  // 一个原生依赖不划算），不加 Navigator 路由，点击一律用**已经在用的**
  // url_launcher 外开浏览器 —— 和网关 openMode='external' 是同一条路径。

  /// 全局 Navigator key：前台弹窗要有 BuildContext 才能 showDialog，而消息是从
  /// Service 里进来的，手上没有任何 context。main.dart 把它挂到 MaterialApp 上即可。
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// 本次判定拿到的 B 面地址。推送里的 deeplink_path 是**相对路径**（服务端强制
  /// 校验，守 ADR-0002：客户端永不内置域名），要拼在它上面才是完整地址。
  ///
  /// 判 A 的设备这里是 null —— 于是点推送什么也不会发生。后端本来就只推
  /// last_gate_mode='B' 的设备，这里再挡一道：万一有历史 token 残留在 B 名单里，
  /// 也不会把一台正在被审核的设备带去 B 面。
  String? _bBase;

  /// 基址是否已定：判 A，或判 B 且补完归因参数。之前点开的推送先存在 [_pendingTap]。
  bool _baseSettled = false;

  /// 基址定下来之前用户点开的那条推送。冷启点通知时 getInitialMessage 在 Firebase 初始化后
  /// 立刻就回来，比网关判定（最长 6s）+ 等归因（最长约 4s）早得多，不存着就丢了。只留最后一条。
  RemoteMessage? _pendingTap;

  /// 三条收消息的路径只订阅一次。
  bool _listening = false;

  void _listen() {
    if (_listening) return;
    _listening = true;
    // App 在前台：系统不展示，自己弹。
    FirebaseMessaging.onMessage.listen(_onForeground, onError: (_) {});
    // App 在后台，用户点了托盘里的通知。
    FirebaseMessaging.onMessageOpenedApp.listen(_onTapped, onError: (_) {});
    // App 已被杀死，用户点通知冷启 —— 这条只在启动时取一次。
    unawaited(_consumeInitial());
  }

  Future<void> _consumeInitial() async {
    try {
      final m = await FirebaseMessaging.instance.getInitialMessage();
      if (m != null) _onTapped(m);
    } catch (_) {
      // 忽略：取不到初始消息不影响 App。
    }
  }

  /// 前台收到：弹一个卡片。标题和正文优先取 notification 段，纯 data 消息则取
  /// data 里的同名字段 —— 后端两种都可能发。两者都空就不弹（空弹窗比不弹更糟）。
  void _onForeground(RemoteMessage m) {
    final n = m.notification;
    final title = n?.title ?? m.data['title'] ?? '';
    final body = n?.body ?? m.data['body'] ?? '';
    if (title.isEmpty && body.isEmpty) return;
    _showPopup(title, body, m.data['deeplink_path']);
  }

  /// 用户点了通知：有落地地址就外开浏览器，没有就什么都不做（App 已经打开了）。
  /// 基址还没定就先存着，定了再开（见 [_pendingTap]）。
  void _onTapped(RemoteMessage m) {
    if (!_baseSettled) {
      _pendingTap = m;
      return;
    }
    final url = _resolve(m.data['deeplink_path']);
    if (url != null) unawaited(_open(url));
  }

  /// 判 B 后补上归因参数的 B 面地址（见 TrackingService.decorateBSideUrl）。
  /// 推送点开的页面以它为基址，才会带上 af_id / af_campaign。判 A 的设备不更新。
  void updateBSideUrl(String url) {
    if (_bBase != null) _bBase = url;
    _settleBase();
  }

  /// 基址定了：补开之前存着的那条推送。判 A 时 _resolve 返回 null，存的那条就此作废。
  void _settleBase() {
    _baseSettled = true;
    final m = _pendingTap;
    _pendingTap = null;
    if (m != null) _onTapped(m);
  }

  /// 相对路径 + B 面基址 → 完整地址，并带上基址的参数（见 resolveAgainstBSide）。
  /// 任何一环缺失或非法都返回 null，不猜不兜底。
  Uri? _resolve(String? path) {
    final base = _bBase;
    if (base == null || path == null || path.isEmpty) return null;
    final b = Uri.tryParse(base);
    if (b == null) return null;
    return resolveAgainstBSide(b, path);
  }

  Future<void> _open(Uri url) async {
    try {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (_) {
      // 忽略：没浏览器 / 地址打不开，不弹错误打扰用户。
    }
  }

  /// 前台弹窗。用 AlertDialog 而不是自绘卡片 —— 15 个包主题各不相同，交给各自的
  /// ThemeData 去配色才能都不走样。
  ///
  /// 「View」的地址在点的时候才拼：弹窗可能出现在等归因的那几秒里，到用户点时基址多半已补上
  /// af_id / af_campaign。弹窗出现时就拼不出地址的（判 A、判定之前）不给「View」。
  void _showPopup(String title, String body, String? path) {
    final hasLink = _resolve(path) != null;
    final ctx = navigatorKey.currentContext;
    if (ctx == null) return; // 还没挂上树：丢掉这条，不排队不重试。
    // ignore: discarded_futures
    showDialog<void>(
      context: ctx,
      builder: (c) => AlertDialog(
        title: title.isEmpty ? null : Text(title),
        content: body.isEmpty ? null : Text(body),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(c).pop(),
            child: const Text('Close'),
          ),
          if (hasLink)
            TextButton(
              onPressed: () {
                Navigator.of(c).pop();
                final link = _resolve(path);
                if (link != null) unawaited(_open(link));
              },
              child: const Text('View'),
            ),
        ],
      ),
    );
  }
}
