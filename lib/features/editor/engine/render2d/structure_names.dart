import 'package:yusal/features/editor/engine/core/analysis/structure_gaps.dart';
import 'package:yusal/features/editor/engine/core/document/house_document.dart';
import 'package:yusal/service/settings/settings.dart';

/// Names of what carries the house and of the works of its stages.

String structureSystemName(StructureSystem? s) => switch (s) {
      StructureSystem.confined => tr3(
          '砌体加构造柱圈梁',
          'Темірбетонмен қоршалған қалау',
          'Кладка с железобетонным обрамлением',
          'Confined masonry',
          ky: 'Темир-бетон менен курчалган калоо',
          uz: 'Temir-beton bilan oʻralgan terma'),
      StructureSystem.frame => tr3(
          '混凝土框架填充墙',
          'Темірбетон қаңқа, арасы толтырма',
          'Железобетонный каркас с заполнением',
          'Concrete frame with infill',
          ky: 'Темир-бетон каркас, арасы толтурма',
          uz: 'Temir-beton karkas, orasi toʻldirma'),
      StructureSystem.bearing => tr3(
          '砖墙承重', 'Көтергіш қалау қабырға', 'Несущая кладка', 'Bearing masonry',
          ky: 'Көтөрүүчү калоо дубал', uz: 'Yuk koʻtaruvchi terma devor'),
      null => tr3('没选', 'Таңдалмаған', 'Не выбрано', 'Not chosen',
          ky: 'Тандалган эмес', uz: 'Tanlanmagan'),
    };

/// What it means on the site.
String structureSystemNote(StructureSystem s) => switch (s) {
      StructureSystem.confined => tr3(
          '先砌墙，再浇柱和圈梁',
          'Алдымен қабырға, сосын тіреу мен белдеу құйылады',
          'Сначала стены, потом сердечники и пояс',
          'Walls first, then ties and belts are cast',
          ky: 'Адегенде дубал, анан тирөөч менен белдөө куюлат',
          uz: 'Avval devor, keyin ustuncha va belbogʻ quyiladi'),
      StructureSystem.frame => tr3(
          '先浇柱和梁，再砌墙',
          'Алдымен баған мен арқалық, сосын қабырға',
          'Сначала колонны и балки, потом стены',
          'Columns and beams first, then walls',
          ky: 'Адегенде колонна менен устун, анан дубал',
          uz: 'Avval ustun va toʻsin, keyin devor'),
      StructureSystem.bearing => tr3('墙自己承重', 'Жүкті қабырғаның өзі көтереді',
          'Нагрузку несут сами стены', 'The walls carry by themselves',
          ky: 'Жүктү дубал өзү көтөрөт', uz: 'Yukni devorning oʻzi koʻtaradi'),
    };

String memberName(MemberKind k) => switch (k) {
      MemberKind.column =>
        tr3('柱', 'Баған', 'Колонна', 'Column', ky: 'Колонна', uz: 'Ustun'),
      MemberKind.tie => tr3(
          '构造柱', 'Байланыстырғыш тіреу', 'Сердечник', 'Tie column',
          ky: 'Байланыштыруучу тирөөч', uz: 'Bogʻlovchi ustuncha'),
      MemberKind.beam =>
        tr3('梁', 'Арқалық', 'Балка', 'Beam', ky: 'Устун', uz: 'Toʻsin'),
    };

/// Why something that holds the house up is not counted.
String structureGapText(StructureGap g) => switch (g) {
      StructureGap.leftOut => tr3(
          '没算进去', 'Есепке кірмеген', 'Не посчитано', 'Left out',
          ky: 'Эсепке кирген эмес', uz: 'Hisobga kirmagan'),
      StructureGap.size => tr3(
          '缺尺寸', 'Өлшемі жоқ', 'Нет размеров', 'No size given',
          ky: 'Өлчөмү жок', uz: 'Oʻlchami yoʻq'),
      StructureGap.place => tr3(
          '缺位置', 'Орны көрсетілмеген', 'Не указано место', 'No place given',
          ky: 'Орду көрсөтүлгөн эмес', uz: 'Joyi koʻrsatilmagan'),
      StructureGap.steel => tr3(
          '缺钢筋', 'Арматурасы жоқ', 'Нет арматуры', 'No bars given',
          ky: 'Арматурасы жок', uz: 'Armaturasi yoʻq'),
    };

String get noDataName =>
    tr3('数据不足', 'Дерек жеткіліксіз', 'Мало данных', 'Not enough data',
        ky: 'Маалымат жетишсиз', uz: 'Maʼlumot yetarli emas');

String get notNeededName => tr3('不需要', 'Қажет емес', 'Не нужно', 'Not needed',
    ky: 'Керек эмес', uz: 'Kerak emas');

String workPackageName(String id) => switch (id) {
      'site' => tr3('脚手架、运输、接入', 'Мінбелер, жеткізу, қосылу',
          'Леса, доставка, подключение', 'Scaffolding, delivery, mains',
          ky: 'Тепкич, жеткирүү, кошулуу', uz: 'Havoza, yetkazish, ulanish'),
      'dig' => tr3('挖土', 'Жер қазу', 'Земляные работы', 'Digging',
          ky: 'Жер казуу', uz: 'Yer qazish'),
      'bed' =>
        tr3('垫层', 'Төсем', 'Подушка', 'Bed', ky: 'Төшөлмө', uz: 'Yostiq'),
      'footing' => tr3('基础', 'Іргетас', 'Фундамент', 'Foundation',
          ky: 'Пайдубал', uz: 'Poydevor'),
      'dampproof' => tr3('防水和保温', 'Гидрооқшау мен жылытқыш',
          'Гидроизоляция и утепление', 'Damp-proofing and insulation',
          ky: 'Гидроизоляция жана жылуулоо',
          uz: 'Gidroizolyatsiya va izolyatsiya'),
      'backfill' => tr3('回填土', 'Кері толтыру', 'Обратная засыпка', 'Backfill',
          ky: 'Кайра толтуруу', uz: 'Qayta toʻldirish'),
      'groundFloor' => tr3(
          '底层地面', 'Нөлдік еден', 'Пол по грунту', 'Ground floor slab',
          ky: 'Нөлдүк пол', uz: 'Zamin poli'),
      'blind' => tr3('散水', 'Отмостка', 'Отмостка', 'Apron',
          ky: 'Отмостка', uz: 'Otmostka'),
      'masonry' => tr3('砌外墙', 'Сыртқы қабырға', 'Наружные стены', 'Outer walls',
          ky: 'Сырткы дубал', uz: 'Tashqi devor'),
      'innerMasonry' => tr3(
          '砌内墙', 'Ішкі қабырға', 'Внутренние стены', 'Inner walls',
          ky: 'Ички дубал', uz: 'Ichki devor'),
      'column' => memberName(MemberKind.column),
      'beam' => memberName(MemberKind.beam),
      'tieColumn' => memberName(MemberKind.tie),
      'lintel' => tr3('门窗过梁', 'Маңдайша', 'Перемычки', 'Lintels',
          ky: 'Маңдайча', uz: 'Peremichka'),
      'ringBeam' => tr3('圈梁', 'Белдеу', 'Армопояс', 'Ring beam',
          ky: 'Белдөө', uz: 'Belbogʻ'),
      'slab' => tr3('楼板和楼梯', 'Қабатаралық плита мен баспалдақ',
          'Перекрытия и лестница', 'Floor slabs and stairs',
          ky: 'Кабат аралык плита жана тепкич',
          uz: 'Qavatlararo plita va zina'),
      'roofFrame' => tr3(
          '屋顶结构', 'Шатыр қаңқасы', 'Каркас крыши', 'Roof structure',
          ky: 'Чатыр каркасы', uz: 'Tom karkasi'),
      'roofCover' => tr3('屋面和保温', 'Шатыр жабыны мен жылытқыш',
          'Кровля и утепление', 'Roof covering and insulation',
          ky: 'Чатыр жабуусу жана жылуулоо',
          uz: 'Tom qoplamasi va izolyatsiya'),
      'windows' => tr3('窗和外门', 'Терезе мен сыртқы есік',
          'Окна и наружные двери', 'Windows and outer doors',
          ky: 'Терезе жана сырткы эшик', uz: 'Deraza va tashqi eshik'),
      'facade' =>
        tr3('外墙保温和饰面', 'Қасбет', 'Фасад', 'Facade', ky: 'Фасад', uz: 'Fasad'),
      'underfloor' => tr3('地面下的管道', 'Еден астындағы құбырлар',
          'Трубы под полом', 'Pipes under the floor',
          ky: 'Пол астындагы түтүктөр', uz: 'Pol ostidagi quvurlar'),
      'services' => tr3(
          '水电暖', 'Су, электр, жылу', 'Инженерные сети', 'Services',
          ky: 'Суу, электр, жылуулук', uz: 'Suv, elektr, issiqlik'),
      'screed' => tr3('地面找平', 'Еден стяжкасы', 'Стяжка пола', 'Floor screed',
          ky: 'Пол стяжкасы', uz: 'Pol styajkasi'),
      'finish' => tr3('墙面和地面', 'Қабырға мен еден әрлеуі', 'Отделка стен и пола',
          'Walls and floors',
          ky: 'Дубал жана пол жасалгасы', uz: 'Devor va pol pardozi'),
      'doorsInt' => tr3(
          '室内门', 'Ішкі есіктер', 'Межкомнатные двери', 'Inner doors',
          ky: 'Ички эшиктер', uz: 'Ichki eshiklar'),
      _ => tr3('其他', 'Басқа', 'Прочее', 'Other', ky: 'Башка', uz: 'Boshqa'),
    };
