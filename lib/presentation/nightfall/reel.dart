import '../../data/database/app_database.dart';
import '../../domain/entities/outline_chapter.dart';

const scenes = ['whale', 'isle', 'train'];
String sceneAsset(int index) =>
    'assets/textures/${scenes[index % scenes.length]}.png';

// 演示故事只在内存中生成。用户从某一幕接写时才把选中的开场写入新书。
const openings = [
  (
    title: '鲸 背 之 城',
    name: 'The City Afloat',
    lines: [
      '那年冬天，鲸第一次游过了我家的窗。',
      '它背上的城，家家户户亮着灯。',
      '只有我失踪七年的那间卧室，一片漆黑。',
      '我伸出手，轻轻敲了敲那扇窗。',
      '里面也响了三声。',
    ],
  ),
  (
    title: '借 光 的 人',
    name: 'The Lightkeeper',
    lines: [
      '灯塔每晚都把光借给一个迷路的人。',
      '天一亮，他们会把光装在信封里寄回来。',
      '今天的信很薄。拆开来，里面只有一片雪。',
      '我认出了信封上自己的字迹。',
      '寄信的日子，是明天。',
    ],
  ),
  (
    title: '第 零 站',
    name: 'Station Zero',
    lines: [
      '末班车开过雪山，车厢里多了一个春天。',
      '桃花顺着窗缝落进我手心。',
      '邻座的小女孩抬起头，问我还记不记得她。',
      '我摇头。她递来一张车票。',
      '票根的背面，贴着我六岁时的照片。',
    ],
  ),
];

List<Inspiration> sampleCards(int scene) {
  final time = DateTime.utc(2000);
  final lines = openings[scene].lines;
  return [
    for (int i = 0; i < lines.length; i++)
      Inspiration(
        id: i + 1,
        content: lines[i],
        cardOrder: i,
        createdAt: time,
        updatedAt: time,
      ),
  ];
}

class Stop {
  Stop(this.chapter, this.section, List<Inspiration>? source)
    : cards = [...?source]
        ..sort((a, b) {
          final order = a.cardOrder.compareTo(b.cardOrder);
          return order != 0 ? order : a.id.compareTo(b.id);
        });
  final Chapter chapter;
  final Section? section;
  final List<Inspiration> cards;
  String get title => section == null
      ? chapter.title
      : '${chapter.title}  ·  ${section!.title}';
  (int, int) get location => (chapter.id, section?.id ?? 0);
}

typedef Shot = ({Stop stop, Inspiration? card});

/// 原书中直接挂章的文字仍属于该章。空章和空节也保留可落笔的位置。
List<Shot> storyShots(
  List<OutlineChapter> outline,
  Map<int, List<Inspiration>> chapters,
  Map<int, List<Inspiration>> sections,
) {
  final result = <Shot>[];
  void add(Stop stop) {
    if (stop.cards.isEmpty) result.add((stop: stop, card: null));
    for (final card in stop.cards) {
      result.add((stop: stop, card: card));
    }
  }

  for (final entry in outline) {
    final chapter = entry.chapter;
    add(Stop(chapter, null, chapters[chapter.id]));
    for (final section in entry.sections) {
      add(Stop(chapter, section, sections[section.id]));
    }
  }
  return result;
}
