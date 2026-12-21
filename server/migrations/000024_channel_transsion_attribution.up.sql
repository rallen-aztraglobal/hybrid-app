-- 渠道级「传音归因」开关（ADR-0022 修订，2026-12-09）：原判据只有「应用商店为传音（store.code=tr）」，
-- 现在运营也要能给非传音商店的包手动打开，传音商店的包也能关掉。
--
-- 可空（三态）是刻意的：NULL = 未显式配置，回落默认规则（商店为传音即开），存量行为与加列前一字不差；
-- TRUE/FALSE = Console 渠道表单里显式指定，优先于默认规则。故此处**不做任何回填**
-- （生产走 GORM AutoMigrate，回填 SQL 本来也不会执行，三态才能保证存量传音包不被误关）。
ALTER TABLE channel
  ADD COLUMN transsion_attribution TINYINT(1) NULL DEFAULT NULL AFTER adjust_default_tracker;
