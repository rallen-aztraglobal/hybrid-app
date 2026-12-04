-- 传音商店渠道的 Adjust 默认跟踪链接（ADR-0022）。
--
-- adjust_default_tracker：运营在该渠道的 Adjust app 里、网络 Transsion Holdings 下建好 tracker 后
-- 填入的 tracker token。APK 在 Adjust.initSdk 前 setDefaultTracker，Palm Store 的安装才会记到传音名下。
-- 仅传音商店（store.code=tr）的渠道可填，由业务侧校验（internal/service/channel.go）。
-- NOT NULL DEFAULT ''：存量渠道加列后为空串，等价于「不设置 default tracker」，行为与加列前一致。
ALTER TABLE channel
  ADD COLUMN adjust_default_tracker VARCHAR(32) NOT NULL DEFAULT '' AFTER extra_query;
