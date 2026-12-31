import 'package:flutter/material.dart';
import 'package:yusal/features/editor/engine/core/house_core.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/constant/tokens.dart';
import 'package:yusal/features/editor/widgets/editor_kit.dart';
import 'package:yusal/features/shared/brand/yicon.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// What the computed pages of the editor share: how their cards are laid
/// out, and the notes under them, which the user can write anew.
extension OtherTabsPart on HouseEditorState {
  Widget page(List<Widget> children) =>
      ListView(padding: const EdgeInsets.fromLTRB(12, 14, 12, 40), children: [
        for (final c in children) ...[c, const SizedBox(height: 12)]
      ]);

  /// Two columns on wide screens, one on phones.
  Widget grid2(List<Widget> cards) => LayoutBuilder(builder: (context, c) {
        final columns = c.maxWidth >= 860 ? 2 : 1;
        if (columns == 1) {
          return Column(children: [
            for (final card in cards) ...[card, const SizedBox(height: 12)]
          ]);
        }
        final left = <Widget>[];
        final right = <Widget>[];
        for (var i = 0; i < cards.length; i++) {
          (i.isEven ? left : right)
              .addAll([cards[i], const SizedBox(height: 12)]);
        }
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(children: left)),
          const SizedBox(width: 12),
          Expanded(child: Column(children: right)),
        ]);
      });

  /// Default advice per section; the user's own text replaces it.
  String defaultNote(String key) {
    final f = history.present.extras.foundation;
    final buried = f.height - f.plinth;
    return switch (key) {
      'foundation' => tr3(
          '外墙和承重墙下按 ${f.width}×${f.height} 做条形基础；隔墙基础${f.partitions ? '已按 ${f.partitionWidth}×${f.partitionHeight} 计入' : '未计入，可在上面打开'}。高 ${f.height} mm、埋深 $buried mm 属于浅埋基础，只适合冻深较浅、土质为砂或砂砾的地区，而且必须做砂砾石垫层、外侧 XPS 和保温散水。黏土地基或冻深 1.5–2 m 的地区，要么把基础加深到冻深以下，要么请结构师按浅埋保温基础计算。动工前先挖一个 1.5 m 的探坑看土层和地下水。',
          'Сыртқы және көтергіш қабырғалардың астында ${f.width}×${f.height} таспалы іргетас; қалқа іргетасы ${f.partitions ? '${f.partitionWidth}×${f.partitionHeight} етіп есептелді' : 'есепке кірмеген, жоғарыда қосуға болады'}. Биіктігі ${f.height} мм, тереңдігі $buried мм — таяз іргетас, тек қату таяз, құм не құм-қиыршық топырақты аймаққа жарайды; құм-қиыршық төсеме, сыртқы XPS пен жылы отмостка міндетті. Саз топырақта не қату 1,5–2 м жерде іргетасты қату тереңдігінен төмен түсіріңіз не конструктор есептесін. Бастамас бұрын 1,5 м шұңқыр қазып, топырақ пен жер асты суын қараңыз.',
          'Под наружными и несущими стенами — ленточный фундамент ${f.width}×${f.height}; фундамент под перегородки ${f.partitions ? '${f.partitionWidth}×${f.partitionHeight} учтён' : 'не учтён, его можно включить выше'}. Высота ${f.height} мм, глубина заложения $buried мм — это мелкозаглублённый фундамент, он подходит только для районов с небольшой глубиной промерзания и песчаным или песчано-гравийным грунтом; обязательны песчано-гравийная подушка, наружный XPS и утеплённая отмостка. На глинистом грунте или при промерзании 1,5–2 м заглубите фундамент ниже глубины промерзания либо закажите у конструктора расчёт мелкозаглублённого утеплённого фундамента. Перед началом работ выкопайте шурф глубиной 1,5 м и посмотрите грунт и грунтовые воды.',
          'Under outer and load-bearing walls: a ${f.width}×${f.height} strip foundation; the foundation under partitions is ${f.partitions ? 'included at ${f.partitionWidth}×${f.partitionHeight}' : 'not included; you can turn it on above'}. Height ${f.height} mm, depth $buried mm: this is a shallow foundation, suitable only where frost depth is small and the soil is sand or sand and gravel; a sand and gravel bed, outer XPS and an insulated apron are required. On clay soil or with 1.5–2 m frost depth, take the foundation below frost depth or have an engineer design a frost-protected shallow foundation. Before starting, dig a 1.5 m test pit and look at the soil and groundwater.',
          ky: 'Сырткы жана көтөрүүчү дубалдардын астында: ${f.width}×${f.height} тасма пайдубал; тосмо дубалдардын астындагы пайдубал ${f.partitions ? '${f.partitionWidth}×${f.partitionHeight} өлчөмүндө кошулган' : 'кошулган эмес; аны жогоруда күйгүзсөңүз болот'}. Бийиктиги ${f.height} мм, тереңдиги $buried мм: бул тайыз пайдубал, тоң тайыз жана топурак кум же кум-шагыл болгон жерде гана жарайт; кум-шагыл төшөмө, сырткы XPS жана жылуу отмостка милдеттүү. Чопо топуракта же тоң 1,5–2 м болсо, пайдубалды тоңдон төмөн түшүрүңүз же инженерге тоңдон корголгон тайыз пайдубалды долбоорлотуңуз. Баштоодон мурун 1,5 м сынамык чуңкур казып, топурак менен жер астындагы сууну караңыз.',
          uz: 'Tashqi va yuk koʻtaruvchi devorlar ostida: ${f.width}×${f.height} lentali poydevor; toʻsiq devorlar ostidagi poydevor ${f.partitions ? '${f.partitionWidth}×${f.partitionHeight} oʻlchamda kiritilgan' : 'kiritilmagan; uni yuqorida yoqishingiz mumkin'}. Balandligi ${f.height} mm, chuqurligi $buried mm: bu sayoz poydevor, muzlash chuqurligi kichik va tuproq qum yoki qum-shagʻal boʻlgan joydagina mos; qum-shagʻal toʻshama, tashqi XPS va isitilgan otmostka majburiy. Loy tuproqda yoki muzlash 1,5–2 m boʻlsa, poydevorni muzlash chuqurligidan pastga tushiring yoki muhandisga muzlashdan himoyalangan sayoz poydevorni loyihalating. Boshlashdan oldin 1,5 m sinov chuquri qazib, tuproq va yer osti suvini koʻring.'),
      'wall' => tr3(
          '寒冷地区不建议纯砖墙不加保温，热工达不到。',
          'Суық климатта жылытқышсыз кірпіш қабырға жылу талабына жетпейді.',
          'В холодном климате кирпичная стена без утеплителя не отвечает теплотехническим требованиям.',
          "In a cold climate a brick wall without insulation doesn't meet thermal requirements.",
          ky: 'Суук климатта жылуулоосуз кыш дубал жылуулук талаптарына жооп бербейт.',
          uz: 'Sovuq iqlimda izolyatsiyasiz gʻisht devor issiqlik talablariga javob bermaydi.'),
      'roof' => history.present.roof.type == RoofType.flat
          ? tr3(
              '寒冷地区平屋顶要注意三点：排水口和落水管容易冻堵，建议加电伴热；积雪荷载按当地规范计算；女儿墙内侧防水上翻不少于 300 mm，并留一个检修上人孔。',
              'Суық аймақта тегіс шатырдың үш маңызды жері бар: су қабылдағыш пен құбыр қатуы мүмкін — электр жылытқыш қойыңыз; қар жүктемесін жергілікті норма бойынша есептеңіз; парапет ішіне гидрооқшауды кемінде 300 мм көтеріп, шатырға шығатын люк қалдырыңыз.',
              'У плоской крыши в холодном климате три важных момента: водоприёмная воронка и водосточная труба могут замёрзнуть — установите электрообогрев; снеговую нагрузку рассчитывайте по местным нормам; гидроизоляцию заведите на внутреннюю сторону парапета не менее чем на 300 мм и оставьте люк для выхода на крышу.',
              'A flat roof in a cold climate needs three things: the roof drain and downpipe can freeze, so add heating cable; size the snow load by local codes; take the waterproofing at least 300 mm up the inside of the parapet and leave a roof hatch.',
              ky:
                  'Суук климатта жалпак чатырга үч нерсе керек: чатыр воронкасы менен суу агызуучу түтүк тоңушу мүмкүн, ысытуучу кабель кошуңуз; кар жүгүн жергиликтүү ченемдер боюнча эсептеңиз; гидроизоляцияны парапеттин ички жагынан кеминде 300 мм көтөрүп, чатырга чыгуучу люк калтырыңыз.',
              uz:
                  'Sovuq iqlimda tekis tomga uch narsa kerak: tom voronkasi va suv quvuri muzlashi mumkin, isituvchi kabel qoʻshing; qor yuklamasini mahalliy meʼyorlar boʻyicha hisoblang; gidroizolyatsiyani parapetning ichki tomonidan kamida 300 mm koʻtaring va tomga chiqish lyukini qoldiring.')
          : tr3(
              '坡屋顶注意檐口保温连续、屋脊通风和雪挡。',
              'Еңісті шатырда карниз жылытқышы үзіліссіз, жотада желдету және қар ұстағыш болсын.',
              'У скатной крыши утеплитель на карнизе должен быть непрерывным, конёк — вентилируемым, нужны снегозадержатели.',
              'On a pitched roof the insulation must be continuous at the eaves, the ridge vented, and snow guards fitted.',
              ky: 'Жантык чатырда жылуулоочу карниздин тушунда үзгүлтүксүз болушу, кырчасы желдетилиши жана кар кармагычтар орнотулушу керек.',
              uz: 'Nishabli tomda izolyatsiya karniz qismida uzluksiz boʻlishi, tizmasi shamollatilishi va qor tutgichlar oʻrnatilishi kerak.'),
      'floor' => tr3(
          '卫生间和厨房在找平层上面再加一道防水，墙根上翻 200–300 mm。',
          'Жуыну бөлмесі мен ас үйде тағы бір гидрооқшау салып, қабырғаға 200–300 мм көтеріңіз.',
          'В санузле и на кухне поверх стяжки уложите ещё один слой гидроизоляции и заведите его на стены на 200–300 мм.',
          'In the bathroom and kitchen lay another waterproofing layer over the screed and take it 200–300 mm up the walls.',
          ky: 'Ванна бөлмө менен ашканада стяжканын үстүнө дагы бир гидроизоляция катмарын төшөп, дубалга 200–300 мм көтөрүңүз.',
          uz: 'Hammom va oshxonada styajka ustidan yana bir gidroizolyatsiya qatlamini yotqizing va devorga 200–300 mm koʻtaring.'),
      'style' => tr3(
          '全家席地而坐吃饭、喝茶，所以地面温度最重要。',
          'Отбасы еденде отырып тамақ ішеді, сондықтан еденнің жылы болуы ең маңызды.',
          'Вся семья ест и пьёт чай, сидя на полу, поэтому важнее всего температура пола.',
          'The whole family eats and drinks tea sitting on the floor, so floor temperature matters most.',
          ky: 'Бүт үй-бүлө жерде отуруп тамак ичип, чай ичет, ошондуктан полдун температурасы эң маанилүү.',
          uz: 'Butun oila yerda oʻtirib ovqatlanadi va choy ichadi, shuning uchun pol harorati eng muhim.'),
      'windows' => tr3(
          '建议 PVC 多腔型材配双中空 (三玻) 玻璃。',
          'Көпкамералы ПВХ профиль мен екі камералы (үш әйнекті) шыны пакет ұсынылады.',
          'Рекомендуются многокамерный ПВХ-профиль и двухкамерный стеклопакет (три стекла).',
          "Multi-chamber PVC frames with double-chamber glazing units (three panes) are recommended.",
          ky: 'Көп камералуу ПВХ рамалар эки камералуу айнек пакеттер (үч айнек) менен сунушталат.',
          uz: 'Koʻp kamerali PVX romlar ikki kamerali oyna paketlari (uch oyna) bilan tavsiya etiladi.'),
      'doors' => tr3(
          '锅炉房门的耐火等级和开启方向请按燃气验收要求确认。',
          'Қазандық есігінің отқа төзімділігін газ қабылдау талабына сай нақтылаңыз.',
          'Огнестойкость и направление открывания двери котельной уточните по требованиям газовой приёмки.',
          "Check the boiler room door's fire rating and swing against the gas inspection requirements.",
          ky: 'Казандыктын эшигинин өрткө туруктуулугун жана ачылуу тарабын газ текшерүүнүн талаптары менен салыштырыңыз.',
          uz: 'Qozonxona eshigining yongʻinga chidamliligi va ochilish tomonini gaz nazorati talablari bilan solishtiring.'),
      'areas' => tr3(
          '实算按墙体内边净尺寸计算。图纸标注面积可在表中填写，差值大于 2 m² 标红。',
          'Есеп қабырғаның ішкі таза өлшемі бойынша. Сызбадағы ауданды кестеге жазуға болады; айырмасы 2 м²-ден асса қызыл.',
          'Расчёт ведётся по внутренним чистым размерам стен. Площадь по чертежу можно вписать в таблицу; если разница больше 2 м², она выделяется красным.',
          'Calculated from the clear inside dimensions of the walls. You can enter the drawing area in the table; a difference over 2 m² is shown in red.',
          ky: 'Дубалдардын ички таза өлчөмдөрүнөн эсептелет. Чийме аянтын таблицага киргизсеңиз болот; 2 м² ашык айырма кызыл менен көрсөтүлөт.',
          uz: 'Devorlarning ichki sof oʻlchamlaridan hisoblanadi. Chizma maydonini jadvalga kiritishingiz mumkin; 2 m² dan ortiq farq qizil bilan koʻrsatiladi.'),
      'qty' => tr3(
          '按模型尺寸自动计算，未计损耗、钢筋搭接以外的附加和抹灰。',
          'Модель өлшемдері бойынша автоматты есептелген; шығын мен сылақ кірмейді.',
          'Рассчитано автоматически по размерам модели; отходы, штукатурка и прочие добавки (кроме нахлёста арматуры) не учтены.',
          "Calculated automatically from the model's dimensions; waste, plaster and other extras (except rebar laps) aren't included.",
          ky: 'Моделдин өлчөмдөрүнөн автоматтык түрдө эсептелет; ысырап, шыбак жана башка кошумчалар (арматуранын кабатталышынан тышкары) кирбейт.',
          uz: 'Model oʻlchamlaridan avtomatik hisoblanadi; isrof, suvoq va boshqa qoʻshimchalar (armatura ustma-ustligidan tashqari) kirmaydi.'),
      _ => '',
    };
  }

  Widget editableNote(String key, {Color? color}) {
    final t = Tokens.of(context);
    final own = history.present.extras.notes[key];
    return InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () async {
          final value = await askText(
              tr3('编辑说明', 'Жазбаны өзгерту', 'Изменить примечание',
                  'Edit the note',
                  ky: 'Эскертмени түзөтүү', uz: 'Izohni tahrirlash'),
              own ?? defaultNote(key),
              multiline: true);
          if (value == null) return;
          action('SetNote', {
            'key': key,
            'value': value.trim() == defaultNote(key) ? '' : value
          });
        },
        child: Stack(children: [
          Note(own ?? defaultNote(key), color: color),
          Positioned(
              right: 0,
              top: 12,
              child: Icon(YIcons.edit, size: 13, color: t.muted)),
        ]));
  }
}
