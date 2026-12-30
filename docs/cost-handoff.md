# 造价改造交接（2026-12-28）

给下一位接手的人。任务状态以任务表 `Uisal-Task-Tracker.csv` 为准，这里只写它放不下的东西。

## 代码在哪里

| 仓库 | 分支 | 基线（dev） | 最后的代码提交 |
|---|---|---|---|
| eq-devs/yusal | `claude/project-thread-w8akta` | `e4fe51a` | `6942efa` |
| eq-devs/yusal-api | `claude/project-thread-w8akta` | `011f7c6` | `049edf7` |

2026-12-29 经用户同意合并进 `dev`，没有部署，没有发布。环境：Linux 云端容器，Flutter 3.47.3，Dart 3.13.3，Go 1.27.5，MongoDB 在 Docker 里。

## 状态

48 项已验证，3 项部分验证，3 项阻塞。

| 任务 | 状态 | 缺什么 |
|---|---|---|
| D01 | 阻塞 | 生产服务器只读权限。线上定时器、快照日期、手机实际取到的价格都没看过 |
| D06 | 阻塞 | 获授权的板材、木材、砖价表。导入和预览已经写好 |
| V02 | 阻塞 | 真实项目的工程量单、发票、实付金额 |
| U11 | 部分 | 真机读屏、真机横屏 |
| G05 | 部分 | 真机帧率、内存、耗电 |
| V03 | 部分 | 已合并进 `dev`；部署、灰度、线上监测还要用户授权 |

## 造价怎么算的

一条路径，不要再开第二条：

1. `engine/core/analysis/` 里的 `roof_sheets.dart`、`linear_cut.dart`、`block_layout.dart`、`surface_layout.dart`算出每张板、每根料、每块砖。
2. `analysis/materials.dart` 列出要买的东西。
3. `analysis/material_prices.dart` 给每个规格定价：自己的价、供应商报价、地区价、示例价。
4. `analysis/cost_estimate.dart` 把它们加成预算。清单、阶段、导出、热力图都从这份结果里读。

- 同一种材料的不同规格各有自己的价，键是 `key/规格`（`ownPriceKey`）。
- 界面只从 `houseEstimate` 拿估价，带缓存；架构测试不许别处直接调用 `estimateCost`。
- 人工按工作量算。百分比只用于没有工价的行。
- 造到哪一步存在 `CostDetails.scope`：主体、毛坯、简装，哪些行算进去写在 `analysis/cost_scope.dart`。文件只有改过范围才写成第 6 版，其余仍是第 5 版，旧应用能打开。
- 冷阁楼有顶棚梁和顶棚板（`roof_timber.dart`）。梁高按跨度的 1/24 取，是经验值，不是结构计算。
- 示例价里的 `doorOuter`（其他外门）和 `atticFloor`（顶棚板）是占位数，服务端价目表还没有这两个键。
- 旧的整项单价只剩：土方、脚手架、散水、楼梯、围栏、水井、化粪池、接入费。
- 采购、收货、付款是 `CostDetails.events` 里的流水，只追加；写错了用冲销。撤销和恢复旧版本都不会动它们（`document/site_records.dart`）。整份文档互相替换时，先按编号取并集（`withEventsOf`）。
- 新命令 `SetCostDetails`、`RecordSite`、`CopyRoom`、`ResizeOpenings` 不在语音助手的列表里。要放进去，先过 yusal-api 的考试。

## 数字变了多少

都用示例价，坚戈。

| 房子 | 预算，之前 | 预算，现在 | 清单，之前 | 清单，现在 |
|---|---|---|---|---|
| 模板，平屋顶 | 26 541 723 | 26 369 170 | 13 228 173 | 16 278 358 |
| 模板，双坡金属瓦 | 28 062 643 | 25 327 472 | 12 223 099 | 15 011 752 |
| 模板，双坡彩钢板 | 27 402 471 | 24 955 422 | 12 037 807 | 14 829 120 |
| 模板，四坡 | 27 587 329 | 25 190 860 | 12 054 265 | 14 994 864 |
| 两层双坡 | 24 151 382 | 21 953 927 | 10 530 873 | 12 606 119 |

清单变高，是因为以前漏了东西，或和预算用了两套价。没有统一降价。这些不是市场价，也没有和真实项目比过。

估价一次：普通房子 0.07 变 0.83 毫秒，大房子（72 间）0.18 变 2.43 毫秒。慢在每次都真的排版。云端电脑测的，不是手机。2026-12-31 起，算过的墙、屋顶和排版会留着：同一台 Mac 上 72 间由 2.0 降到 0.63 毫秒，改一面墙后由 5.0 降到 1.4 毫秒。

上面是 2026-12-28 的数。2026-12-29 又改了门、人工和顶棚，现在的数看 `PRINT_HOUSES=1 flutter test test/cost/benchmark_houses_test.dart`。

五栋基准房每个阶段的上下限还没有外部依据，全部待校准。找到依据就填进同一个测试，连同出处。

## 算例和场景

- L01、L02、R01–R05、W01–W04、B01–B05、Q01–Q09、M01、M02、I01–I05：`test/cost/plan_cases_test.dart`，都调用产品代码。
- 场景：

| 编号 | 测试 |
|---|---|
| E01、E02 | `test/cost/pages_test.dart`、`test/market_pricing_test.dart` |
| E03–E05 | yusal-api `internal/module/pricing`、`tool/prices` |
| E06 | `test/cost/details_test.dart` |
| E07–E09 | `test/cost/ledger_test.dart`、`quotes_test.dart`、`surfaces_test.dart`、`test/wall_cost_test.dart` |
| E10 | `test/cost/pages_test.dart` |
| E11 | `test/cost/live_test.dart`、`test/interaction_reset_test.dart` |
| E12 | `test/cost/pages_test.dart`（存下的方案、报价确认）、`test/cost_choices_test.dart` |
| E13 | `test/cost/details_test.dart`、`pages_test.dart` |
| E14 | `test/storage_test.dart`、`test/house_codec_fuzz_test.dart`、`test/house_safety_test.dart`。真机之间交换文件没测 |
| E15 | `test/house_safety_test.dart`、`test/project_owners_test.dart`、`test/storage_test.dart` |
| E16 | `test/platform/publish_private_test.dart`、`test/builder_link_test.dart`、`test/cost/export_test.dart` |
| E17 | `pages_test.dart`，俄文、320 宽、200% 字号。真机没测 |
| E18 | 只有电脑上的基准，没有真机 |
| E19 | `test/cost/export_test.dart` |
| E20 | `test/cost/plan_cases_test.dart`，固定种子随机，小题和穷举比 |

## 跑过的检查

- 客户端基线：1855 过，14 跳过。
- 客户端现在：分三组跑全量，2005 过，16 跳过，2 个失败。两个都已修好并重跑通过：石材外墙的旧单价预期，语音命令列表多了两条。之后只改了大字号的页头和图例，又重跑了 50 个编辑器测试文件，337 过。
- `flutter analyze --fatal-infos lib test` 没有问题。引擎目录格式检查通过。
- 服务端 `scripts/check.sh` 通过（含竞态和 MongoDB），采集器 22 个测试通过。

大字号截图：`SHOTS_OUT=/tmp/s SHOTS_LANG=ru SHOTS_WIDTH=320 SHOTS_TEXT=2 flutter test test/cost/pages_test.dart`。

## 下一步

1. 用户在真机上试造价页、热力图、复制房间，再决定是否发布。
2. 有服务器权限后做 D01：先读 yusal-api 的 `docs/price-sources.md`。
3. 有报价文件后做 D06：`go run ./cmd/importprices` 先不加 `-write` 看预览。
4. 有真实项目后做 V02：把实付金额和 `estimateCost` 的结果逐行对。
