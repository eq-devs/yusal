import 'package:flutter_test/flutter_test.dart';
import 'package:yusal/localization/messages.dart';
import 'package:yusal/service/settings/settings.dart';

/// Messages the design core sends back to the editor (rejected edits and
/// layout checks) must read in Kazakh and Russian too, not fall back to the
/// Chinese the core writes them in.
void main() {
  final chinese = RegExp('[一-鿿]');
  const shown = [
    // Layout checks R11, R12, R13.
    '卫生间的门直接开向厨房，气味和卫生都不好。可以把门改到走廊或门厅一侧。',
    '厨房没有窗，白天也要开灯，做饭的油烟也散不出去。可以在外墙上加一扇窗。',
    '这扇门宽 0.60 米，偏窄，建议不小于 0.70 米。',
    '入户门宽 0.80 米，偏窄，建议不小于 0.90 米。',
    // A door into the air upstairs, a room shut off from the house.
    '二楼外墙上的这扇门外面没有阳台，会踩空。可以加阳台，或把门换成窗。',
    '厨房只能从外面进，和屋里不通。可以在内墙上加一扇门。',
    // Cutting a corner off the outline.
    '缺角长宽至少 0.60 米，并给房子留出至少 1.50 米',
    '缺角的边与已有墙线过近，请对齐或留出至少 0.30 米',
    '缺角处有楼梯，请先移动楼梯',
    '缺角处有 2 个门窗，请先移走或删除',
    '这层已经是完整的矩形',
    '这条线是缺角的边，请先恢复矩形外形',
    '房间和楼梯不能放在房屋外（缺角处）',
    // An edit the document rules refuse, e.g. a 2.0 m floor height.
    '操作无法完成：层高不得低于 2400 毫米',
    '操作无法完成：墙厚必须在 60 到 800 毫米之间',
    '操作无法完成：width 必须在 3000 到 100000 毫米之间',
    '操作无法完成：楼梯不能放在顶层',
    // Limits and refusals added with the engine redesign.
    '操作无法完成：层高必须在 2400 到 6000 毫米之间',
    '操作无法完成：门窗宽度必须在 0.20 到 12 米之间',
    '操作无法完成：门窗高度必须在 0.20 到 6 米之间',
    '操作无法完成：窗台高度必须在 0 到 3 米之间',
    '操作无法完成：默认值 outerWallThickness 必须在 60 到 800 毫米之间',
    '操作无法完成：最多 6 层',
    '外墙上不能做矮墙',
    '这一边是外墙，请改房屋的长宽',
    '这里放不下更多家具了',
    '找不到这一层',
    '找不到这个房间',
    '找不到这个门窗',
    '找不到这个楼梯',
    '找不到这条线',
    '门窗位置无效',
    '墙体类型无效',
    '未知屋顶类型',
    // Plot, utilities and schedule.
    '请填写名称',
    '名字最多 30 个字',
    '水电点要在房子里面',
    '还没有宅基地',
    '自带的施工阶段不能删除，可以标记为完成',
    // Where furniture stands and how big it is (T1, T11).
    '家具要放在房子里面',
    '家具不能压在墙上，请挪进房间里',
    '这里转不开，先把它挪到空一点的地方',
    '离地高度不能小于 0',
    '这件家具的长宽要在 1.2 到 4 米、0.7 到 2 米之间',
    '这件家具的高度要在 0.35 到 1.1 米之间',
    '离地高度加上家具的高，不能超过层高 2.8 米',
    '删掉这间房会一起删掉 2 扇门窗',
    // Furniture an edit left in the way (T28).
    '没有地方放下这些家具了',
    '有 3 件家具压在墙上、楼梯上或房子外面，可以把它们挪进房间。',
    // Doors by the corner and the way in (T29).
    '门离墙角至少留 0.10 米',
    '入户门要在一楼的外墙上',
    // A wall drawn against another (T9).
    '离旁边的墙太近了，至少隔开 0.30 米',
    // Money and amounts over what a file holds.
    '数字太大了，最多 21 亿',
  ];
  tearDown(() => appLang = AppLang.zh);

  for (final lang in [AppLang.kk, AppLang.ru]) {
    test('core messages read in ${lang.name}', () {
      appLang = lang;
      for (final m in shown) {
        expect(coreMessage(m), isNot(contains(chinese)), reason: m);
      }
    });
  }

  test('a refused floor height names the limit in Russian', () {
    appLang = AppLang.ru;
    expect(coreMessage('操作无法完成：层高不得低于 2400 毫米'),
        'Действие не выполнено: Высота этажа не может быть меньше 2400 мм');
  });
}
