import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemNavigator;

import '../logic/calculator_logic.dart';
import '../models/calculator_button_config.dart';
import '../ads/ad_placement.dart';
import '../ads/ad_service.dart';
import '../theme/app_colors.dart';
import '../widgets/calculator_button.dart';

/// The main (and only) screen of the calculator app: a display area on top
/// and a grid of buttons below.
class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});

  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  final CalculatorLogic _logic = CalculatorLogic();

  static const List<List<CalculatorButtonConfig>> _buttonRows = [
    [
      CalculatorButtonConfig(label: 'AC', type: CalculatorButtonType.function),
      CalculatorButtonConfig(label: '+/-', type: CalculatorButtonType.function),
      CalculatorButtonConfig(label: '%', type: CalculatorButtonType.function),
      CalculatorButtonConfig(
        label: '÷',
        type: CalculatorButtonType.operatorButton,
      ),
    ],
    [
      CalculatorButtonConfig(label: '7', type: CalculatorButtonType.number),
      CalculatorButtonConfig(label: '8', type: CalculatorButtonType.number),
      CalculatorButtonConfig(label: '9', type: CalculatorButtonType.number),
      CalculatorButtonConfig(
        label: '×',
        type: CalculatorButtonType.operatorButton,
      ),
    ],
    [
      CalculatorButtonConfig(label: '4', type: CalculatorButtonType.number),
      CalculatorButtonConfig(label: '5', type: CalculatorButtonType.number),
      CalculatorButtonConfig(label: '6', type: CalculatorButtonType.number),
      CalculatorButtonConfig(
        label: '-',
        type: CalculatorButtonType.operatorButton,
      ),
    ],
    [
      CalculatorButtonConfig(label: '1', type: CalculatorButtonType.number),
      CalculatorButtonConfig(label: '2', type: CalculatorButtonType.number),
      CalculatorButtonConfig(label: '3', type: CalculatorButtonType.number),
      CalculatorButtonConfig(
        label: '+',
        type: CalculatorButtonType.operatorButton,
      ),
    ],
    [
      CalculatorButtonConfig(label: '⌫', type: CalculatorButtonType.function),
      CalculatorButtonConfig(label: '0', type: CalculatorButtonType.number),
      CalculatorButtonConfig(label: '.', type: CalculatorButtonType.number),
      CalculatorButtonConfig(
        label: '=',
        type: CalculatorButtonType.operatorButton,
      ),
    ],
  ];

  void _onButtonPressed(String label) {
    // 一次「动作」= 按一次「=」，供 interstitial_periodic 的 everyNActions 计数。
    // 不是每次按键：输 1+2 再按 = 是一次计算，不是四次。
    if (label == '=') {
      AdService.instance.countAction();
      _armPeriodicAd();
    }
    setState(() {
      switch (label) {
        case 'AC':
          _logic.clearAll();
          break;
        case '+/-':
          _logic.toggleSign();
          break;
        case '%':
          _logic.inputPercent();
          break;
        case '⌫':
          _logic.delete();
          break;
        case '.':
          _logic.inputDot();
          break;
        case '+':
        case '-':
        case '×':
        case '÷':
          _logic.setOperator(label);
          break;
        case '=':
          _logic.calculateEquals();
          break;
        default:
          _logic.inputDigit(label);
      }
    });
  }

  Timer? _periodicAdTimer;

  /// 周期插屏。拿不到就什么都不发生 —— `showInterstitial` 只放已经预加载好的，
  /// 绝不阻塞用户看计算结果。
  ///
  /// **延迟 600ms 再弹**：按下「=」的瞬间就盖全屏，用户根本没看到自己算出了
  /// 什么，那比广告本身更招骂。
  ///
  /// **用可取消的 Timer 而不是裸 `Future.delayed`**：界面都销毁了还在倒计时、
  /// 回来再拿一个失效的 context 去 push 一个全屏页，是个真实的 bug
  /// （widget 测试里直接报 pending timer）。连按两下「=」也只留最后那一次。
  void _armPeriodicAd() {
    _periodicAdTimer?.cancel();
    _periodicAdTimer = Timer(const Duration(milliseconds: 600), () async {
      if (!mounted) return;
      await AdService.instance.showInterstitial(
        context,
        AdPlacements.interstitialPeriodic,
      );
    });
  }

  @override
  void dispose() {
    _periodicAdTimer?.cancel();
    super.dispose();
  }

  bool _exiting = false;

  /// 退出插屏（`interstitial_exit`）。
  ///
  /// **为什么挂在这一层**：`CalculatorScreen` 是根路由里直接渲染的（见
  /// GateScreen），所以这一层的返回键就是「退出 App」那一下 —— 不是某个二级页
  /// 返回。B 面落地页是 push 上来的，它在栈顶时这个 PopScope 不会触发。
  ///
  /// **拿不到广告就立刻退出，不拦人。** 为了放广告把退出键变得不灵，是 Play
  /// 《干扰性广告》点名的做法。
  Future<void> _exitWithAd() async {
    if (_exiting) return; // 连按两下返回不该放两次广告
    _exiting = true;
    try {
      if (mounted) {
        await AdService.instance.showInterstitial(
          context,
          AdPlacements.interstitialExit,
        );
      }
      await SystemNavigator.pop();
    } finally {
      _exiting = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop) return;
        unawaited(_exitWithAd());
      },
      child: _scaffold(),
    );
  }

  Widget _scaffold() {
    return Scaffold(
      // 底部横幅（home_banner）。AdMob 和自有素材都走这一个控件，
      // 没内容时渲染成零高度 —— 界面与接广告前完全一致。
      bottomNavigationBar: const _HomeBanner(),
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Column(
            children: [
              Expanded(
                flex: 3,
                child: _DisplayArea(
                  equationPreview: _logic.equationPreview,
                  display: _logic.display,
                ),
              ),
              Expanded(
                flex: 5,
                child: Column(
                  children: [
                    for (final row in _buttonRows)
                      Expanded(
                        child: Row(
                          children: [
                            for (final config in row)
                              CalculatorButton(
                                key: ValueKey(config.label),
                                config: config,
                                isActive:
                                    config.type ==
                                        CalculatorButtonType.operatorButton &&
                                    config.label == _logic.pendingOperator,
                                onPressed: () => _onButtonPressed(config.label),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DisplayArea extends StatelessWidget {
  const _DisplayArea({required this.equationPreview, required this.display});

  final String equationPreview;
  final String display;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(
            equationPreview,
            key: const ValueKey('equationPreview'),
            style: const TextStyle(
              color: AppColors.equationPreviewText,
              fontSize: 22,
            ),
            maxLines: 1,
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              display,
              key: const ValueKey('mainDisplay'),
              style: const TextStyle(
                color: AppColors.displayText,
                fontSize: 64,
                fontWeight: FontWeight.w300,
              ),
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// 底部横幅。
///
/// 监听 [AdService]：配置（网关响应）与 SDK 就绪（AdMob 同意书）都是异步到的，
/// 不监听的话这个 const widget 不会重建，横幅就永远不出现。实测踩过。
class _HomeBanner extends StatelessWidget {
  const _HomeBanner();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AdService.instance,
      builder: (context, _) {
        final ad = AdService.instance.banner(AdPlacements.homeBanner);
        if (ad == null) return const SizedBox.shrink();
        return ad;
      },
    );
  }
}
