-- 上架包新增「广告位配置 ads_config」：A 面自有广告素材 + 判 B 弹窗的文案配图。
--
-- 用一个 JSON 文本列而不是建子表：四个广告位加一组节奏参数，结构固定、不需要按行查询，
-- 建表反而更难改。与 push_campaign.extra_data 同一套路（兼容 sqlite 与 mysql）。
--
-- **为空时网关响应与加这一列之前逐字节相同**（ads/popup 都是 omitempty），
-- 所以这一列上线不会改变任何现有上架包的行为。
--
-- 生产 schema 主要靠 GORM AutoMigrate 加列（见 internal/model/model.go AllModels），
-- 本文件是等价备份 / 发版脚本，字段定义须与 model.ListingApp.AdsConfig 的 gorm tag 保持一致。
ALTER TABLE listing_app
  ADD COLUMN ads_config TEXT AFTER open_mode;
