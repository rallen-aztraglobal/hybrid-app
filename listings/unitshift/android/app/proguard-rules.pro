# R8 keep 规则（release 专用）
#
# 背景：AGP 9 起，release 构建**默认开启** R8 混淆 + 资源压缩，而且是 full mode。
# 本工程此前没有任何 keep 规则，于是第一次真正启动 release 包就崩在启动阶段：
#
#   java.lang.RuntimeException: Unable to get provider androidx.startup.InitializationProvider
#   Caused by: Failed to create an instance of androidx.work.impl.WorkDatabase
#
# debug 不混淆，所以这个问题只在 release 包上出现，装上去直接打不开。

# ---- Room（androidx.work 的 WorkDatabase 是 Room 库）----
#
# androidx.work 由 google_mobile_ads → play-services-ads 间接引入，
# 它的 WorkManagerInitializer 在进程启动时就会建 WorkDatabase。
#
# Room 取实现类走的是 `Class.forName(数据库类名 + "_Impl")` —— 纯反射，
# 字节码里没有任何引用。R8 看不见这条边，full mode 下直接把生成的
# `WorkDatabase_Impl` 删掉/改名，于是运行时找不到，抛上面那个异常。
#
# 所以这里要连**类名**一起保住（用 -keep 而不是 -keepclassmembers），
# 并保留 Room 反射调用的无参构造。
-keep class * extends androidx.room.RoomDatabase { <init>(); }
-dontwarn androidx.room.paging.**

# ---- 反射创建的 WorkManager 组件 ----
#
# Worker 子类由 WorkManager 按类名反射实例化，同理不能被删。
-keep class * extends androidx.work.ListenableWorker { <init>(...); }
