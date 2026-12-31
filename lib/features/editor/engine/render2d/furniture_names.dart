import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/engine/core/commands/room_commands.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/features/shared/brand/yicon.dart';

/// Chinese / Kazakh names of furniture kinds, sleeves and layer materials.
const furnitureNames = <FurnitureKind, (String, String)>{
  FurnitureKind.bed: ('双人床', 'Төсек'),
  FurnitureKind.singleBed: ('单人床', 'Бір кісілік төсек'),
  FurnitureKind.wardrobe: ('衣柜', 'Киім шкафы'),
  FurnitureKind.table: ('桌子', 'Үстел'),
  FurnitureKind.diningTable: ('餐桌', 'Ас үстелі'),
  FurnitureKind.chair: ('椅子', 'Орындық'),
  FurnitureKind.sofa: ('沙发', 'Диван'),
  FurnitureKind.desk: ('书桌', 'Жазу үстелі'),
  FurnitureKind.tvStand: ('电视柜', 'Теледидар тұғыры'),
  FurnitureKind.shelf: ('置物架', 'Сөре'),
  FurnitureKind.rug: ('地毯', 'Кілем'),
  FurnitureKind.alasha: ('手织地垫', 'Алаша'),
  FurnitureKind.wallRug: ('挂毯', 'Тұскиіз'),
  FurnitureKind.korpe: ('褥垫', 'Көрпеше'),
  FurnitureKind.cushion: ('靠垫', 'Жастық'),
  FurnitureKind.dastarkhan: ('矮圆桌', 'Дөңгелек үстел'),
  FurnitureKind.sandyq: ('木箱+被褥垛', 'Сандық, жүк'),
  FurnitureKind.bench: ('长凳', 'Ұзын орындық'),
  FurnitureKind.hooks: ('衣挂', 'Ілгіш'),
  FurnitureKind.counter: ('操作台', 'Жұмыс үстелі'),
  FurnitureKind.stove: ('灶台', 'Плита'),
  FurnitureKind.sink: ('水槽', 'Раковина'),
  FurnitureKind.fridge: ('冰箱', 'Тоңазытқыш'),
  FurnitureKind.pantry: ('储物柜', 'Азық шкафы'),
  FurnitureKind.bathtub: ('浴缸', 'Ванна'),
  FurnitureKind.shower: ('淋浴', 'Душ'),
  FurnitureKind.toilet: ('马桶', 'Унитаз'),
  FurnitureKind.basin: ('台盆', 'Қолжуғыш'),
  FurnitureKind.washer: ('洗衣机', 'Кір жуғыш'),
  FurnitureKind.boiler: ('燃气锅炉', 'Газ қазандығы'),
  FurnitureKind.shoeCabinet: ('鞋柜', 'Аяқ киім шкафы'),
  FurnitureKind.terrace: ('露台', 'Терраса'),
  FurnitureKind.porch: ('门廊', 'Есік алды алаңы'),
  FurnitureKind.custom: ('物品', 'Зат'),
};

String furnitureName(FurnitureKind kind) {
  final n = furnitureNames[kind]!;
  return tr(n.$1, n.$2);
}

/// Floor coverings are drawn first so furniture sits on them.
bool isFlatFurniture(FurnitureKind kind) =>
    kind == FurnitureKind.rug || kind == FurnitureKind.alasha;

/// Groups for the furniture palette.
List<(String, List<FurnitureKind>)> furnitureGroups() => [
      (
        tr3('起居', 'Тұрғын', 'Гостиная', 'Living room',
            ky: 'Мейманкана', uz: 'Mehmonxona'),
        [
          FurnitureKind.sofa,
          FurnitureKind.table,
          FurnitureKind.chair,
          FurnitureKind.tvStand,
          FurnitureKind.shelf,
          FurnitureKind.desk,
        ]
      ),
      (
        tr3('哈萨克传统', 'Қазақы', 'Традиционные казахские', 'Traditional Kazakh',
            ky: 'Салттуу казак', uz: 'Anʼanaviy qozoq'),
        [
          FurnitureKind.rug,
          FurnitureKind.alasha,
          FurnitureKind.wallRug,
          FurnitureKind.korpe,
          FurnitureKind.cushion,
          FurnitureKind.dastarkhan,
          FurnitureKind.sandyq,
        ]
      ),
      (
        tr3('卧室', 'Жатын бөлме', 'Спальня', 'Bedroom',
            ky: 'Уктоочу бөлмө', uz: 'Yotoqxona'),
        [
          FurnitureKind.bed,
          FurnitureKind.singleBed,
          FurnitureKind.wardrobe,
        ]
      ),
      (
        tr3('厨房', 'Ас үй', 'Кухня', 'Kitchen', ky: 'Ашкана', uz: 'Oshxona'),
        [
          FurnitureKind.counter,
          FurnitureKind.stove,
          FurnitureKind.sink,
          FurnitureKind.fridge,
          FurnitureKind.pantry,
          FurnitureKind.diningTable,
          FurnitureKind.bench,
        ]
      ),
      (
        tr3('卫浴与设备', 'Жуыну, жабдық', 'Санузел и оборудование',
            'Bathroom and fixtures',
            ky: 'Ванна бөлмө жана сантехника', uz: 'Hammom va santexnika'),
        [
          FurnitureKind.bathtub,
          FurnitureKind.shower,
          FurnitureKind.toilet,
          FurnitureKind.basin,
          FurnitureKind.washer,
          FurnitureKind.boiler,
        ]
      ),
      (
        tr3('门厅与室外', 'Кіреберіс, сыртқы', 'Прихожая и улица',
            'Entrance and outdoors',
            ky: 'Кире бериш жана короо', uz: 'Kirish va hovli'),
        [
          FurnitureKind.shoeCabinet,
          FurnitureKind.hooks,
          FurnitureKind.porch,
          FurnitureKind.terrace,
          FurnitureKind.custom,
        ]
      ),
    ];

IconData furnitureIcon(FurnitureKind kind) => switch (kind) {
      FurnitureKind.bed || FurnitureKind.singleBed => YIcons.bed,
      FurnitureKind.wardrobe ||
      FurnitureKind.pantry ||
      FurnitureKind.shoeCabinet =>
        YIcons.wardrobe,
      FurnitureKind.table ||
      FurnitureKind.diningTable ||
      FurnitureKind.desk =>
        YIcons.table,
      FurnitureKind.chair || FurnitureKind.bench => YIcons.seat,
      FurnitureKind.sofa => YIcons.chair,
      FurnitureKind.tvStand => YIcons.tv,
      FurnitureKind.shelf => YIcons.shelf,
      FurnitureKind.rug ||
      FurnitureKind.alasha ||
      FurnitureKind.korpe =>
        YIcons.rug,
      FurnitureKind.wallRug => YIcons.rug,
      FurnitureKind.cushion => YIcons.cushion,
      FurnitureKind.dastarkhan => YIcons.rug,
      FurnitureKind.sandyq => YIcons.material,
      FurnitureKind.hooks => YIcons.hanger,
      FurnitureKind.counter => YIcons.counter,
      FurnitureKind.stove => YIcons.flame,
      FurnitureKind.sink || FurnitureKind.basin => YIcons.sink,
      FurnitureKind.fridge => YIcons.fridge,
      FurnitureKind.bathtub => YIcons.bath,
      FurnitureKind.shower => YIcons.shower,
      FurnitureKind.toilet => YIcons.toilet,
      FurnitureKind.washer => YIcons.washer,
      FurnitureKind.boiler => YIcons.boiler,
      FurnitureKind.terrace || FurnitureKind.porch => YIcons.deck,
      FurnitureKind.custom => YIcons.grid,
    };

String sleeveName(SleeveKind kind) => switch (kind) {
      SleeveKind.sewer => tr3('下水', 'Кәріз', 'Канализация', 'Drainage',
          ky: 'Канализация', uz: 'Kanalizatsiya'),
      SleeveKind.water => tr3('给水', 'Су', 'Водоснабжение', 'Water supply',
          ky: 'Суу түтүгү', uz: 'Suv taʼminoti'),
      SleeveKind.power =>
        tr3('电缆', 'Кабель', 'Кабель', 'Cable', ky: 'Кабель', uz: 'Kabel'),
      SleeveKind.gas => tr3('燃气', 'Газ', 'Газ', 'Gas', ky: 'Газ', uz: 'Gaz'),
    };

String materialName(LayerMaterial m) => switch (m) {
      LayerMaterial.conc =>
        tr3('混凝土', 'Бетон', 'Бетон', 'Concrete', ky: 'Бетон', uz: 'Beton'),
      LayerMaterial.block =>
        tr3('砌块', 'Блок', 'Блок', 'Block', ky: 'Блок', uz: 'Blok'),
      LayerMaterial.ins => tr3('保温', 'Жылытқыш', 'Утеплитель', 'Insulation',
          ky: 'Жылуулоо', uz: 'Issiqlik izolyatsiyasi'),
      LayerMaterial.earth =>
        tr3('土', 'Топырақ', 'Грунт', 'Soil', ky: 'Топурак', uz: 'Tuproq'),
      LayerMaterial.sand => tr3(
          '砂石', 'Құм-қиыршық', 'Песок и щебень', 'Sand and gravel',
          ky: 'Кум жана шагыл', uz: 'Qum va shagʻal'),
      LayerMaterial.plaster =>
        tr3('抹灰', 'Сылақ', 'Штукатурка', 'Plaster', ky: 'Шыбак', uz: 'Suvoq'),
      LayerMaterial.metal => tr3('卷材', 'Мембрана', 'Мембрана', 'Membrane',
          ky: 'Мембрана', uz: 'Membrana'),
      LayerMaterial.wood => tr3(
          '木/地板', 'Ағаш/еден', 'Дерево/пол', 'Timber/floor',
          ky: 'Жыгач/пол', uz: 'Yogʻoch/pol'),
      LayerMaterial.film =>
        tr3('薄膜', 'Пленка', 'Плёнка', 'Film', ky: 'Пленка', uz: 'Plyonka'),
      LayerMaterial.gyp => tr3('石膏板', 'Гипс', 'Гипсокартон', 'Drywall',
          ky: 'Гипсокартон', uz: 'Gipsokarton'),
    };

/// A room's name as shown: the name the user gave, or for an automatic
/// name, its type in the app's language.
String roomLabel(Room r) => _autoName(r.name) ?? r.name;

/// Every name the app gives a room by itself, in every language, to the
/// key it stands for ("Bedroom" → bedroom).
Map<String, String>? _autoNames;

Map<String, String> _automatic() {
  final cached = _autoNames;
  if (cached != null) return cached;
  final names = <String, String>{
    for (final e in roomNames.entries) e.value: e.key.name,
  };
  final lang = appLang;
  for (final l in AppLang.values) {
    appLang = l;
    for (final t in RoomType.values) {
      names[roomTypeName(t)] = t.name;
    }
    for (final e in wishRoomNames().entries) {
      names[e.value] = e.key;
    }
  }
  appLang = lang;
  return _autoNames = names;
}

/// A name the app gave a room, numbered or not ("Bedroom 2"), in the
/// current language; null for a name the owner gave.
String? _autoName(String name) {
  final m = RegExp(r'^(.*?)(?: (\d+))?$', dotAll: true).firstMatch(name)!;
  final key = _automatic()[m[1]!];
  if (key == null) return null;
  final type = RoomType.values.where((t) => t.name == key).firstOrNull;
  final shown =
      wishRoomNames()[key] ?? (type == null ? null : roomTypeName(type));
  if (shown == null) return null;
  return m[2] == null ? shown : '$shown ${m[2]}';
}

String roomTypeName(RoomType type) => switch (type) {
      RoomType.living => tr3('客厅', 'Қонақ бөлме', 'Гостиная', 'Living room',
          ky: 'Мейманкана', uz: 'Mehmonxona'),
      RoomType.bedroom => tr3('卧室', 'Жатын бөлме', 'Спальня', 'Bedroom',
          ky: 'Уктоочу бөлмө', uz: 'Yotoqxona'),
      RoomType.kitchen =>
        tr3('厨房', 'Ас үй', 'Кухня', 'Kitchen', ky: 'Ашкана', uz: 'Oshxona'),
      RoomType.bathroom => tr3('卫生间', 'Жуыну бөлмесі', 'Санузел', 'Bathroom',
          ky: 'Ванна бөлмө', uz: 'Hammom'),
      RoomType.dining => tr3('餐厅', 'Асхана', 'Столовая', 'Dining room',
          ky: 'Ашкана-конок бөлмө', uz: 'Ovqatlanish xonasi'),
      RoomType.hall => tr3('门厅', 'Кіреберіс', 'Прихожая', 'Hallway',
          ky: 'Кире бериш', uz: 'Dahliz'),
      RoomType.corridor =>
        tr3('走廊', 'Дәліз', 'Коридор', 'Corridor', ky: 'Коридор', uz: 'Koridor'),
      RoomType.storage => tr3('储藏间', 'Қойма', 'Кладовая', 'Storeroom',
          ky: 'Кампа', uz: 'Omborxona'),
      RoomType.boiler => tr3('锅炉房', 'Қазандық', 'Котельная', 'Boiler room',
          ky: 'Казандык', uz: 'Qozonxona'),
      RoomType.custom =>
        tr3('房间', 'Бөлме', 'Комната', 'Room', ky: 'Бөлмө', uz: 'Xona'),
    };

/// A room's name as shown: the name its owner gave it, or, for a name the
/// tool gave automatically, the room type in the current language.
String shownRoomName(Room r) => roomLabel(r);

/// Room names by type in the app's language, for a house drawn from a
/// wish.
Map<String, String> wishRoomNames() => {
      for (final t in RoomType.values)
        if (t != RoomType.custom) t.name: roomTypeName(t),
      'stair': tr3('楼梯间', 'Баспалдақ алаңы', 'Лестничный холл', 'Stair hall',
          ky: 'Тепкич холлу', uz: 'Zinapoya xolli'),
      'family': tr3('起居室', 'Отбасы бөлмесі', 'Общая комната', 'Common room',
          ky: 'Жалпы бөлмө', uz: 'Umumiy xona'),
      'master': tr3(
          '主卧', 'Негізгі жатын бөлме', 'Главная спальня', 'Main bedroom',
          ky: 'Негизги уктоочу бөлмө', uz: 'Asosiy yotoqxona'),
      // The Kazakh house's own rooms.
      'corridor': tr3('走廊', 'Дәліз', 'Коридор', 'Corridor',
          ky: 'Коридор', uz: 'Koridor'),
      'entry': tr3('门厅', 'Кіреберіс', 'Прихожая', 'Hallway',
          ky: 'Кире бериш', uz: 'Dahliz'),
      'boiler': tr3('锅炉房', 'Қазандық', 'Котельная', 'Boiler room',
          ky: 'Казандык', uz: 'Qozonxona'),
    };
