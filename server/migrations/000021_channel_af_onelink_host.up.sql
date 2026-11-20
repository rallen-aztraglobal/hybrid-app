-- 渠道级 AppsFlyer OneLink 子域名（拉活 / App Links）。
--
-- af_onelink_host：每个渠道包在 AF 后台有一个独立的 OneLink 子域名（如 bpocmk001.onelink.me），
-- 一个包一个、不能共用（两个包对同一域名验证 App Links 会让系统弹选择器）。运营在 Console 填写，
-- 沿 manifest → CLI 下发，由 CLI 渲染进 APK 的 App Links intent-filter。
-- 只存规范化后的 host（小写、仅 xxx.onelink.me，不含 scheme/路径），格式与跨渠道唯一性由
-- 业务侧校验（internal/service/channel.go）；空串不能参与唯一索引，所以不加 DB unique 索引。
-- NOT NULL DEFAULT ''：存量渠道加列后为空串，等价于「未配置、不注册 App Links」，行为与加列前一致。
ALTER TABLE channel
  ADD COLUMN af_onelink_host VARCHAR(128) NOT NULL DEFAULT '' AFTER adjust_bp_raw_events;
