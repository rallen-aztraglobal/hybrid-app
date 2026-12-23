import Foundation
import UIKit
import UserNotifications
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

/// FCM 推送接入：配置 Firebase、注册 APNs、取 FCM token 并随「最近一次 AB 面判定结果」上报后端。
///
/// 后端「上架包推送」强制只发 last_gate_mode='B' 的设备，故注册必须带上本次判定 mode。
///
/// 依赖处理：Firebase iOS SDK 通过 SPM 引入，用 `#if canImport(...)` 包裹——
/// **未添加 SPM 包时本文件仍能编译（推送整段 no-op）**，添加后自动启用。步骤见 README_GATE.md。
///
/// 全程容错：推送不可用绝不影响 App 启动或 A/B 呈现。
final class PushService: NSObject {
    static let shared = PushService()
    private override init() {}

    /// 本次启动的 AB 面判定结果，取到 token 时带上上报。
    private var pendingGateMode: String?

    /// 本次判定拿到的 B 面地址。推送里的 deeplink_path 是**相对路径**（服务端强制校验，
    /// 守 ADR-0002：客户端永不内置域名），要拼在它上面才是完整地址。
    private var bBase: URL?

    /// 在 didFinishLaunching 里调用：配置 Firebase、设委托、请求授权并注册 APNs。
    ///
    /// **缺 `GoogleService-Info.plist` 时必须整段跳过。** `FirebaseApp.configure()` 在
    /// 找不到默认配置时是 `[NSException raise:]` —— Objective-C 异常，Swift 侧 catch 不住，
    /// 直接 SIGABRT，App 连主界面都到不了。
    ///
    /// 注意**不能**用 `FirebaseApp.app() == nil` 来做这个判断：未配置时它正好返回 nil，
    /// 那样写等于把执行流送进 configure()，方向恰好反了。唯一可靠的前置检查是
    /// 看 bundle 里到底有没有那份 plist。
    ///
    /// 本包目前就跑在这条降级路径上（plist 待放，见 README_GATE.md §4）：推送整段 no-op，
    /// 不影响网关判定与记账本体。
    func start(_ application: UIApplication) {
        #if canImport(FirebaseCore)
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            return
        }
        if FirebaseApp.app() == nil {
            FirebaseApp.configure()
        }
        #endif
        #if canImport(FirebaseMessaging)
        Messaging.messaging().delegate = self
        #endif
        UNUserNotificationCenter.current().delegate = self
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { _, _ in }
        application.registerForRemoteNotifications()
    }

    /// AppDelegate 收到 APNs token 时转交 Firebase（FCM token 依赖它）。
    func setAPNsToken(_ deviceToken: Data) {
        #if canImport(FirebaseMessaging)
        Messaging.messaging().apnsToken = deviceToken
        #endif
    }

    /// 拿到 AB 面判定结果后调用：记录 mode，并尝试取 FCM token 上报。
    /// token 可能此刻尚未就绪（APNs 未回调）——MessagingDelegate 回调里会再补一次。
    func registerWithGateMode(_ mode: String, bUrl: URL? = nil) {
        pendingGateMode = mode
        // 判 A 的设备不记 B 面基址 —— 推送里的相对路径就无从拼起，点了也跳不走。
        bBase = mode == "B" ? bUrl : nil
        #if canImport(FirebaseMessaging)
        Messaging.messaging().token { [weak self] token, _ in
            guard let self, let token else { return }
            self.report(token: token, gateMode: mode)
        }
        #endif
    }

    /// POST /api/app/listing/register-token，逐个候选基址尝试。
    private func report(token: String, gateMode: String) {
        let payload: [String: String] = [
            "platform": GateConfig.platform,
            "bundleId": GateConfig.bundleId,
            "deviceToken": token,
            "gateMode": gateMode,
            "model": UIDevice.current.systemVersion
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return }
        postToFirstAvailable(body: body, bases: GateConfig.apiBases)
    }

    private func postToFirstAvailable(body: Data, bases: [String]) {
        guard let base = bases.first, let url = URL(string: base + GateConfig.registerTokenPath) else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        req.timeoutInterval = GateConfig.requestTimeout
        URLSession.shared.dataTask(with: req) { [weak self] _, response, _ in
            if let http = response as? HTTPURLResponse, http.statusCode == 200 { return }
            // 该基址不通：尝试下一个候选。
            self?.postToFirstAvailable(body: body, bases: Array(bases.dropFirst()))
        }.resume()
    }
}

#if canImport(FirebaseMessaging)
extension PushService: MessagingDelegate {
    /// FCM token 刷新回调（首次就绪 / 轮换时触发）。带上最近判定 mode 补一次上报。
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken, let mode = pendingGateMode else { return }
        report(token: fcmToken, gateMode: mode)
    }
}
#endif

// ——————————————— 收消息：前台横幅 + 点击跳转 ———————————————
//
// 原先这个类只做「注册」：拿 token 报给后端就不管了。后果是推送只有一半能用 ——
// App 在后台时托盘里能看到（那层是系统画的），但**前台收到什么都不显示**
// （iOS 不实现 UNUserNotificationCenterDelegate 就默认不展示），用户点通知进来
// 也只是冷启到首页，带不了任何落地地址。
//
// 前台这一侧不自绘弹窗：iOS 的 willPresent 直接返回 .banner 就能让系统画出
// 和后台一模一样的横幅，比自己在 window 上叠一个 view 稳得多。
extension PushService: UNUserNotificationCenterDelegate {
    /// App 在前台时收到：让系统照常展示横幅。不返回任何选项等于静默丢弃。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        if #available(iOS 14.0, *) {
            completionHandler([.banner, .list, .sound])
        } else {
            completionHandler([.alert, .sound])
        }
    }

    /// 用户点了通知：有落地地址就外开浏览器，没有就什么都不做（App 已经打开了）。
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        defer { completionHandler() }
        let info = response.notification.request.content.userInfo
        guard let url = resolveDeeplink(info["deeplink_path"] as? String) else { return }
        UIApplication.shared.open(url)
    }

    /// 相对路径 + B 面基址 → 完整地址。任何一环缺失都返回 nil，不猜不兜底。
    ///
    /// 判 A 的设备 bBase 是 nil —— 于是点推送什么也不会发生。后端本来就只推
    /// last_gate_mode='B' 的设备，这里再挡一道：万一有历史 token 残留在 B 名单里，
    /// 也不会把一台正在被审核的设备带去 B 面。
    private func resolveDeeplink(_ path: String?) -> URL? {
        guard let base = bBase, let path, !path.isEmpty else { return nil }
        return URL(string: path, relativeTo: base)?.absoluteURL
    }
}
