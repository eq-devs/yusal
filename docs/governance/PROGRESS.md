# 进度

## 现状地图（2026-11-27）

- **App**（Flutter 3.47.3，247 个 Dart 文件，约 8.3 万行）：feature-first。引擎 `features/editor/engine/core` 是纯 Dart（已由测试锁定）；底层 `constant/ localization/ service/ utils/ features/shared/`；18 个 feature。状态用 Riverpod，读用 `Live`，写用 `attempt()`；每个 feature 一个 `XRepository` 接口 + `HttpXRepository`，测试用 `MockBackend`。
- **API**（Go + Gin + MongoDB，约 2.1 万行）：`internal/module/<x>` 分 controller → service → repository；共用代码在 `internal/pkg/`；AI 网关是独立进程 `internal/gateway`。
- **前后端共享的定义**（单一来源 + 副本 + 双端测试）：`state_machines.json`（状态机）、`voice_tools.json`（语音工具表）、`api_codes.json`（错误码，本轮新增）、`yform.json`（语音小模型格式）、`price_keys.json`（价格地区、币种、价目键，本轮新增）。
- **基线**：API `go vet` + `go test` 全过（MongoDB 集成测试在本地跳过，CI 有 MongoDB）。App `flutter analyze --fatal-infos` 无问题；`flutter test` 940 过、2 个失败：`test/goldens/plan_goldens_test.dart` 的两张图，在 Linux 上渲染与 macOS 基线不同，未改动的 dev 上同样失败（CI 跑在 macOS）。

## 第 1 轮（2026-11-27）

| 批次 | 仓库 | 内容 | 防回归 |
|---|---|---|---|
| 1 | API | `post`/`snapshot`/`backup`/auth 的通用错误哨兵和 `fail()` 并入 `apperr`；手写 `ShouldBindJSON` 换成 `apperr.Bind`；删除无调用方的 `admin.ErrSelf`/`ErrRestricted` | `TestOneErrorVocabulary` |
| 2 | API + App | 错误码契约 `docs/api_codes.json`；App 补齐 4 个没有名字的错误码，语音浮层不再写裸字符串；删除没有页面也没有后端的手机验证码登录 | `TestCodesContract`、`api_codes_test.dart` |
| 3 | App | 账号 JSON 解析移到 `service/api/`；`ProjectStore` 不再引用编辑器渲染器，由 `main()` 注入；feature 依赖清单棘轮；Material 图标棘轮 | `architecture_test.dart` 的 `dependency direction`、`design_system_test.dart` |
| 4 | App | 手写的 JSON 列表解析换成 `utils/json.dart` 的 `jsonStrings`/`jsonMaps`；编辑器导出日期用引擎的 `formatDay` | — |
| 5 | API + App | 价格地区、币种、价目键的前后端契约 `docs/price_keys.json`（原来只靠注释同步） | `TestPriceKeysContract`、`price_keys_test.dart` |
| — | API | CLAUDE.md、README、`rules.go` 里指向已不存在的 `lib/platform/...` 的路径改成现在的位置 | — |

ADR：[0001 错误词汇](adr/0001-error-vocabulary.md)、[0002 依赖方向](adr/0002-dependency-direction.md)。

## 第 2 轮（2026-11-27）：q 确认"全部做"

| 批次 | 仓库 | 内容 | 防回归 |
|---|---|---|---|
| 6 | App | 拆 feature 循环：跨 feature 打开页面改用 `shared/ui/routes.dart` 的 `Destination`（`app.dart` 穷尽 `switch`）；`requireLogin` 不再引用 auth；举报、申诉、认证、提醒、反馈拆成 `features/trust`；`PlanViewer` 归 editor，`SiteTab` 归 coop，`ShellNav` 归 shared/ui；语音的后端契约、`DesignHost`、表单动作放回正确的层。依赖清单删除，换成分层无环规则 | `architecture_test.dart`：层只引用下层、同层 feature 无环 |
| 7 | App | 两个 `money()` 合成一个分组函数 `groupDigits`：所有语言用空格（平台金额约 47 处调用用的规则，编辑器约 41 处原来中英文用逗号）；`money()` 只负责加 ₸ 和单位 | `money_test.dart` |
| 8 | App | PR 63（语音设置）移植到现有目录：`me/pages/voice_settings.dart`、`voice/state/reply_reader.dart`、`service/voice/*`，新文案补齐六种语言 | `read_aloud_test.dart` |
| 9 | App | 按 YIcons 风格新画 73 个图标并生成字体，替换全部 Material 图标（只留苹果登录的苹果标志） | `design_system_test.dart` |

ADR 0002 增加了"分层无环"的修订。

## 第 3 轮（2026-12-17）：不再静默吞掉错误

| 批次 | 仓库 | 内容 | 防回归 |
|---|---|---|---|
| 10 | App | 新增 `FirebaseSetup.report(error, stack, where:)`：Firebase 就绪时把错误作为非致命错误记到 Crashlytics（`where` 是固定的代码位置，不含用户内容；`FormatException` 去掉原文；`ApiFailure` 是网络或服务器的正常回答，不记），调试时打印，测试用 `onReport` 观察。`lib/` 里 86 个丢弃错误的 `catch (_)` 逐个处理：读写设计、索引、本地缓存、导入导出、预览等 53 处改为上报；4 处收窄到具体类型（`FormatException`、`ApiFailure`）；其余在块里写明为什么可以忽略（可选步骤、清理后重新抛出、引擎 core 不能上报）。回退值和流程不变 | `architecture_test.dart` 的 `caught errors`：没有空且无注释的 catch；无类型的 `catch (_)` 只减不增（现 29 个）；`error_report_test.dart`、`storage_report_test.dart` |

## 第 4 轮（2026-12-17）：线上问题可追查，设计文件解码做模糊测试

| 批次 | 仓库 | 内容 | 防回归 |
|---|---|---|---|
| 11 | App | 服务器每个回答都带 `X-Request-Id`，日志按它记一行。`ApiFailure` 新增可选的 `requestId`：信封里的错误、读不懂的回答、刷新令牌失败、仓库直接解码的回答都带上；没有回答（断网）或旧服务器为 null。5xx 记为"最后一次服务器故障"，同时设为 Crashlytics 键 `last_request_id`，之后的崩溃报告能对上服务器日志；退出登录时清掉。`ApiFailure` 仍不上报。界面不显示这个 id。反馈附带的环境信息没有加：后端 `feedback.Context` 是固定字段，未知键会被丢掉 | `http_backend_test.dart` 的 `the server's request id` |
| 14 | App | `house_codec_fuzz_test.dart`：以模板、哈萨克模板、带全部附加信息的房子、36 间的大平面和两个样例文件为种子，做字节层（随机、截断、翻转、插入、删除、拼接）和 JSON 结构层（换值、删键、重复 id、换类型、超大数、长字符串、深层嵌套、重复键）的变异；每个输入不得抛异常、不得很慢，能打开的必须能再编码并原样读回；也直接测 `decodeV1`，把整数逐个换成 32/64 位极值。本地跑了约 25 万个输入，没有发现抛异常的输入。找到两个问题并修复：嵌套很深的 JSON 解析耗时随深度平方增长（5 万层约 5 秒），现在超过 256 层直接按 `NOT_JSON` 拒绝；−2^63 的绝对值还是它自己，32 位范围检查用 `abs()` 放过了它，附加信息里会被读入并算进造价，现在两处都直接比较上下界 | `house_codec_fuzz_test.dart`（默认约 4 千个输入，`FUZZ_N`/`FUZZ_SEED`/`FUZZ_ONLY` 可加量或重放） |

## 第 5 轮（2026-12-17）：评论分页，反馈带上服务器故障 id

| 批次 | 仓库 | 内容 | 防回归 |
|---|---|---|---|
| 12 | App | 房子的评论按页读：`PostRepository.commentPage` 每页 30 条评论（各带回复），按服务器的 `X-Next-Cursor` 往下翻（`ApiClient.request` 加了可选的 `headers` 回调读这个头）；第一页随房子一起来，列表离底部约一屏时读下一页，读的时候末尾显示一行骨架。`state/` 的 `CommentPages` 管已读的页，房子页、评论弹层和 @ 候选共用：一页全被过滤成空就继续读，每次最多 5 页；游标不变就当到底；任何写操作后第一页刷新，已读的旧页按同样页数重读，列表不缩回去。通知打开某条评论时先往下读，最多 10 页，找到再滚过去，找不到滚到评论区。标题的数字改用房子的 `comment_count`。`MockBackend` 按后端规则分页；旧的 `comments()` 只留在测试替身里 | `comment_pages_test.dart`、`http_backend_test.dart` 的 `a house's comments, a page at a time` |
| 11b | App | 反馈的环境信息带上最后一次服务器故障的 `X-Request-Id`：用户开着"附带环境信息"且退出登录前有过 5xx 时，`HttpFeedbackRepository` 在 context 里加 `last_request_id`；关掉或没有故障时不带这个键。加在仓库层，反馈页列出的环境信息里看不到它；后端只收 `[A-Za-z0-9._-]{1,64}`，旧后端直接忽略。`MockBackend` 照旧原样保存 context | `feedback_page_test.dart` 的 `the last server fault's request id` |

## 第 6 轮（2026-12-17）：出错的部件、核心漏斗统计、两处可靠性修复

| 批次 | 仓库 | 内容 | 防回归 |
|---|---|---|---|
| 9 | App | `FailedPart` 代替 Flutter 的灰色错误块（`main()` 里 `FailedPart.install()`，调试版仍是红框）：小部件变成一块安静的灰块，最多一个图标；占满屏幕的部件给一句话和一个动作：下面有页面就返回，没有就重试（重建出错的那个部件）。错误本身照旧经 `FlutterError.onError` 上报 | `failed_part_test.dart`；`ui_shots/error_shots_test.dart` 出图供审阅 |
| 10 | App | 核心漏斗的 8 个 Analytics 事件（业主批准的清单）：`design_created`（`source`）、`design_first_saved`、`view_3d_opened`、`cost_opened`、`post_published`、`sign_in`（`method`，邮箱另有 `register`）、`comment_posted`（`reply`）、`voice_command`（`result`）。事件名和参数值只在 `lib/service/funnel.dart` 的 `Funnel` 里定义，每个事件一个方法；都在操作成功后记一次，重建、重试、失败不记；不发任何个人信息或内容。"第一次保存"看设计文件自己的"修改时间 = 创建时间"，不新增存储。3D 和预算在编辑器的页面 setter 里记，标签、首页卡片、语音哪条路进来都只记一次。`FirebaseSetup.onEvent` 让测试看到每个事件。事件表见 [architecture.md](../architecture.md#统计事件analytics) | `funnel_test.dart`（含事件名和参数名符合 Firebase 规则）、`platform/funnel_test.dart` |
| 15 | App | 设计归属表（`project-owners`）读不出来时，`load()` 以前当成空表：下一次列表把手机上所有设计都归给当时登录的账号并存下来，新建设计也会用只有一条的表覆盖原表。现在读不出来返回 null，列表和新建都不再写它：这次列表显示的和以前一样，但没有设计换主人，表恢复可读后一切照旧；值不是字符串的表在 `load()` 里就算读不出来（以前惰性 `cast`，到列表时才抛错）。读不出来的表一直读不出来时，手机上的设计对每个登录的账号都可见，这需要产品决定（见 TASKS）。本地缓存和界面偏好的 Hive 盒子打不开时每次调用都会重试并上报，现在用 `FirebaseSetup.report(once: true)`：每个位置每次运行只报一次，仍然每次重试 | `project_owners_test.dart`、`storage_once_test.dart` |
