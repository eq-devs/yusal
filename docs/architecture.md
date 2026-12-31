# Üisal 客户端架构

_2026-11-22，feature-first 结构；2026-12-27 设计工具拆分。_

```
lib/
  main.dart        只做启动：runApp(BootGate())
  app.dart         Boot（启动步骤）、BootGate、HouseApp（主题、语言、路由）
  constant/        theme.dart、tokens.dart：颜色、间距、字号
  localization/    l10n.dart、messages*.dart：中文 / 哈萨克语 / 俄语
  service/         api/（ApiClient：HTTP、令牌、会话）、storage/（本地设计）、
                   settings/、firebase、push、update、voice（朗读）
  utils/           小工具
  features/
    shared/        ui/（页面骨架、组件、Live）、motion/、brand/、
                   model/（平台模型）、state/（session）
    <feature>/     page.dart · pages/ · widgets/ · state/ · repository/ · model/ · util/
    editor/        设计工具：page.dart（界面骨架）+ state/editor_controller.dart，
                   tabs/ tools/ widgets/ cost/（界面各块），
                   engine/{core,render2d,render3d}（房屋引擎和绘图）
    projects/      设计列表（HouseHome）和“怎么开始”
```

## 一个 feature 怎么写

以一个 feature `x` 为例：

```dart
// repository/x_repository.dart
abstract interface class XRepository { Future<List<X>> list(); }

final class HttpXRepository implements XRepository {
  HttpXRepository(this.api);
  final ApiClient api;
  @override
  Future<List<X>> list() async => …api.request('GET', '/client/x')…;
}

final xRepositoryProvider =
    Provider<XRepository>((ref) => HttpXRepository(ApiClient.app));

// state/x.dart
final xListProvider = FutureProvider.autoDispose<List<X>>(
    (ref) => ref.watch(xRepositoryProvider).list());

// page.dart
Live<List<X>>(provider: xListProvider, builder: (context, list) => …);
```

- **读：** `Live(provider: …)` 显示 `state/` 里的 provider。后端每次写操作后 `Live` 自动刷新，具体规则：
  - 一串连续的写操作只刷新一次；
  - 页面被盖住时不刷新；
  - 换了账号时立刻清空；
  - 刷新失败时保留已经显示的数据。
- **写：** `attempt(context, () => context.read(xRepositoryProvider).save(…))`，失败时弹出本地化的提示，未登录时先打开登录页。
- **会话：** 所有 repository 共用 `ApiClient.app`，它负责令牌、当前账号和变更通知。
- **测试：** 用 `MockBackend` override 掉各个 repository provider（见 `test/support/`）。

## 设计工具怎么写

- **改房子只有一条路。** `EditorController`（`editor/state/editor_controller.dart`）持有撤销历史、派生几何、当前楼层、选中对象和保存状态。命令先用 `run` 算出结果（不改任何东西），再用 `commitState` / `commit` 落成一步撤销；撤销、重做、改名、语音的一句一组也都走它。`test/architecture_test.dart` 不允许别处直接改 `history`。
- **界面各块是普通文件。** `page.dart` 里只有状态字段、生命周期、语音接口和 `build`；其余是 `extension … on HouseEditorState`，按内容放在 `tabs/`、`tools/`、`widgets/`、`cost/`。每个文件 import `page.dart` 和 `editor_parts.dart`（导出所有这些文件，只给设计工具自己用）。新功能放进对应文件，不往 `page.dart` 里加方法。
- **刷新。** 这些 extension 里用 `update(() => …)`，不用 `setState`（它是 protected）。
- 不再用 `part`：`part` 文件和它的库共享所有私有名字，分层检查看不进去。`test/architecture_test.dart` 让 `part` 的数量和超过 1500 行的文件数量都只减不增。

## 依赖方向（由测试强制）

`test/architecture_test.dart` 检查：

- 顶层目录只能是上面这几个，每个 feature 只能用上面列出的子目录；
- `features/editor/engine/core` 是纯 Dart，只引用自己和 `package:meta`；
- 底层（`constant/`、`localization/`、`service/`、`utils/`、`features/shared/`）只能引用底层和引擎 core，不能引用任何 feature；
- 每个 feature 分三层：数据（`repository/`、`model/`）← 状态（`state/`）← 界面（其余）。下层不能引用上层，本 feature 和别的 feature 都一样；
- 同一层里，feature 之间不能有环。

一个 feature 打开另一个 feature 的页面时，不引用那个页面，而是用 `shared/ui/routes.dart` 里的目的地：`pushPage(context, (_) => pageFor(ToDemand(id)))`。`app.dart` 的 `appPage` 用一个穷尽的 `switch` 把每个目的地变成页面，新加目的地不写页面就编译不过；`main()` 和测试里设置 `Routes.pages = appPage`。通知和推送里的引用用 `openRef`。

`test/platform/design_system_test.dart` 另外限制 Material 图标：图标一律用 YIcons（`tool/brand/icons.json`，`python3 tool/brand/gen_yicons.py` 生成字体和 `yicons.dart`），唯一例外是苹果登录按钮上的苹果标志。

后端错误码：yusal-api 的 `docs/api_codes.json` 在这里有一份副本，`test/platform/api_codes_test.dart` 检查每个服务端错误码都能落到一个 `ApiCodes` 上。

## 统计事件（Analytics）

除了自动的页面浏览，核心漏斗的事件都在 `lib/service/funnel.dart` 的 `Funnel` 里定义，每个事件一个方法，别处不写事件名。每次用户操作成功后只记一次；重建、重试、失败都不记。只发下表里的参数，不发姓名、邮箱、任何 id、文字、标题、价格或设计内容。`test/funnel_test.dart` 和 `test/platform/funnel_test.dart` 检查每个事件只在该记的时候记一次，名字都符合 Firebase 的规则。

| 事件 | 什么时候 | 参数 |
|---|---|---|
| `design_created` | 新设计存到本机后 | `source`：`blank` 按长宽、`sketch` 画外形、`template` 模板、`wizard` 回答问题、`voice` 语音、`import` 导入文件、`reuse` 用别人的房子开始、`variant` 另存方案、`restore` 从备份恢复 |
| `design_first_saved` | 一个设计第一次保存成功（以文件里“修改时间 = 创建时间”判断；导入或恢复的、以前改过的设计不算） | 无 |
| `view_3d_opened` | 从别的页面切到 3D 外观或室内漫游（两者之间切换不算） | 无 |
| `cost_opened` | 打开预算页（包括从首页的预算卡片直接打开） | 无 |
| `post_published` | 房子发布到社区成功 | 无 |
| `builder_link_created` | 给工匠的新链接建好（把同一条再发一次不算） | 无 |
| `drawing_exported` | 图纸交出去了（在分享框里取消的不算） | `format`：`pdf` 整套 / `png` 一张平面图 |
| `builder_price_received` | 工匠的回复第一次在这台设备上看到，每条回复只记一次 | 无 |
| `builder_prices_used` | 工匠的价格放进了造价 | 无 |
| `first_payment_recorded` | 一套房子记下第一笔付款 | 无 |
| `sign_in` | 登录成功 | `method`：`google` / `apple` / `email`；邮箱另有 `register`：1 注册、0 登录 |
| `comment_posted` | 点评或回复发出成功 | `reply`：0 点评、1 回复 |
| `voice_command` | 说出的一句话有了结果（打字的不算，被下一句打断的不算） | `result`：`ok` / `failed` |
| `intro_page` | 引导的某一页第一次出现（每次打开引导，每页只记一次） | `page`：1 到 7 |
| `intro_skip` | 在引导里点“跳过” | `page`：在第几页跳过，1 到 7 |
| `intro_view` | 点了第一页三个词里的一个 | `view`：`plan` 图纸 / `house` 3D / `cost` 造价 |
| `intro_opening` | 第一页的自动演示结束（每次打开引导只记一次） | `by`：`played` 演完、`tap` 被点打断、`swipe` 被滑打断、`tilt` 被倾斜打断 |

另有一个旧事件 `vision_vote`（愿景页投票），不在漏斗里。

治理进度、任务池和架构决策记录在 [`docs/governance/`](governance/)。
