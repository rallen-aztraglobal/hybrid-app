-- 渠道级落地页自定义附加参数。
--
-- extra_query：运营在 Console 填写的附加 query（如 channel=fb&lang=en），存规范化后的值、不带前导 ?。
-- 随 /api/app/config 运行时下发，APK 加载 ${域名URL}?palcode=X&<extra_query>，改参数不用重新打包；
-- 与上架包 listing_app.extra_query 同一套规范化规则（internal/service/landing_url.go）。
-- NOT NULL DEFAULT ''：存量渠道加列后为空串，等价于「无附加参数」，行为与加列前一致。
ALTER TABLE channel
  ADD COLUMN extra_query VARCHAR(1024) NOT NULL DEFAULT '' AFTER af_onelink_host;
