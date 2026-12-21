package com.havenbrook.baccaratroad5271

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        createPushChannel()
    }

    /**
     * 建推送通知渠道。
     *
     * Android 8 起，通知「响不响、震不震、弹不弹横幅、用户能不能单独关掉」全由渠道定，
     * 发推送时带什么参数都改不了。不建渠道时 FCM 会退回它自带的兜底渠道，那个是
     * IMPORTANCE_DEFAULT：只进托盘、不震、**不弹悬浮横幅** —— 用户不下拉通知栏就看不见。
     *
     * 所以这里显式建一个 IMPORTANCE_HIGH 的渠道，配合清单里的
     * `default_notification_channel_id`，让推送能浮出来。
     *
     * 每次启动都调用是安全的：渠道已存在时 createNotificationChannel 只更新名称和描述，
     * **不会**覆盖用户自己改过的重要性/声音设置（那部分一旦建好就归用户管，App 改不动）。
     * 正因如此，渠道的 importance 只有第一次建的时候说了算 —— 以后要升级只能换新 id。
     */
    private fun createPushChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val mgr = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager ?: return
        val channel = NotificationChannel(
            PUSH_CHANNEL_ID,
            PUSH_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        )
        channel.enableVibration(true)
        channel.enableLights(true)
        mgr.createNotificationChannel(channel)
    }

    companion object {
        /** 与 AndroidManifest 里的 default_notification_channel_id 必须一致。所有上架包统一用这个。 */
        private const val PUSH_CHANNEL_ID = "updates"

        /** 用户在系统设置里看到的渠道名。游戏和工具通用，不按包定制 —— 好维护。 */
        private const val PUSH_CHANNEL_NAME = "Updates"
    }
}
