import 'package:flutter/material.dart';
import 'package:yusal/service/settings/settings.dart';
import 'package:yusal/features/editor/page.dart';
import 'package:yusal/features/editor/editor_parts.dart';

/// Which pages the editor offers and which is open.
extension TabListPart on HouseEditorState {
  /// The ten pages in the order of their three groups.
  List<(String, String)> get editorTabs => [
        (
          'plan',
          tr3('2D 平面', '2D жоспар', '2D-план', '2D plan',
              ky: '2D план', uz: '2D reja')
        ),
        (
          'site',
          tr3('宅基地', 'Учаске', 'Участок', 'Site', ky: 'Участок', uz: 'Uchastka')
        ),
        (
          'iss',
          tr3('问题清单', 'Мәселелер тізімі', 'Список замечаний', 'Issue list',
              ky: 'Маселелер тизмеси', uz: 'Muammolar roʻyxati')
        ),
        (
          'ext',
          tr3('3D 外观', '3D сыртқы көрініс', '3D-вид снаружи', '3D exterior',
              ky: '3D сырткы көрүнүш', uz: '3D tashqi koʻrinish')
        ),
        (
          'walk',
          tr3('室内漫游', 'Ішкі серуен', 'Прогулка по дому',
              'Walk through the house',
              ky: 'Үйдүн ичин кыдыруу', uz: 'Uy ichini aylanish')
        ),
        (
          'cost',
          tr3('预算', 'Смета', 'Смета', 'Estimate', ky: 'Смета', uz: 'Smeta')
        ),
        (
          'qty',
          tr3('门窗与工程量', 'Есік-терезе және көлем', 'Проёмы и объёмы работ',
              'Openings and quantities',
              ky: 'Эшик-терезе жана көлөмдөр', uz: 'Eshik-derazalar va hajmlar')
        ),
        (
          'build',
          tr3('施工进度', 'Құрылыс кестесі', 'График строительства',
              'Build schedule',
              ky: 'Курулуш графиги', uz: 'Qurilish jadvali')
        ),
        (
          'det',
          tr3('构造细节', 'Құрылым бөлшектері', 'Детали конструкции',
              'Construction details',
              ky: 'Конструкция деталдары', uz: 'Konstruksiya tafsilotlari')
        ),
        (
          'heat',
          tr3('保温采暖', 'Жылу', 'Тепло', 'Heating', ky: 'Жылытуу', uz: 'Isitish')
        ),
      ];

  String get proPagesLabel => tr3('专业页面', 'Кәсіби беттер',
      'Профессиональные страницы', 'Professional pages',
      ky: 'Кесипкөй барактар', uz: 'Professional sahifalar');

  String get proPagesHint => tr3(
      '门窗与工程量、施工进度、构造细节、保温采暖',
      'Есік-терезе мен көлем, кесте, құрылым, жылу',
      'Проёмы и объёмы, график, конструкция, тепло',
      'Openings and quantities, schedule, construction, heating',
      ky: 'Эшик-терезе жана көлөм, график, конструкция, жылуулук',
      uz: 'Eshik-deraza va hajm, jadval, konstruksiya, issiqlik');

  /// Whether the professional pages are listed.
  bool get proPages => ref.read(settingsProvider).pro;

  /// The pages a row or a list offers. The issue list is not one of them:
  /// it is reached from the hint on the plan and from "design check".
  bool listedTab(String key) =>
      key != 'iss' && (proPages || !HouseEditorState.proTabs.contains(key));

  /// The listed pages of [group].
  List<String> tabsOf(String group) => [
        for (final key in HouseEditorState.tabGroups[group]!)
          if (listedTab(key)) key
      ];

  /// The listed page that stands for the open one: the plan while its
  /// issue list is open.
  String get listedTabNow => tab == 'iss' ? 'plan' : tab;

  /// Turn the professional pages on or off. Turning them off while one is
  /// open returns to the estimate, the page they sit beside.
  void setProPages(bool on) {
    ref.read(settingsProvider.notifier).setPro(on);
    if (!on && HouseEditorState.proTabs.contains(tab)) {
      lastInGroup.remove('build');
      showTab('cost');
    }
  }

  String get tabGroup => HouseEditorState.tabGroups.entries
      .firstWhere((e) => e.value.contains(tab))
      .key;

  /// Asked for by name (a link on another page, the voice): the
  /// professional pages are listed from then on.
  void listPro(String value) {
    if (HouseEditorState.proTabs.contains(value) &&
        !ref.read(settingsProvider).pro) {
      ref.read(settingsProvider.notifier).setPro(true);
    }
  }

  Widget tabBody(bool wide) => switch (tab) {
        'plan' => planTab(wide),
        'ext' || 'walk' => sceneTab(wide),
        'site' => siteTab(wide),
        'det' => detailsTab(wide),
        'heat' => heatTab(wide),
        'qty' => quantitiesTab(wide),
        'cost' => costTab(wide),
        'build' => buildTab(wide),
        _ => issuesTab(wide),
      };
}
