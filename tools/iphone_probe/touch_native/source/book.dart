import 'dart:math' as math;

typedef BranchId = (int chapter, int section);

class BookWindow {
  BookWindow(this.capacity);
  final int capacity;
  final _ids = <int>[];
  int _next = 0, selected = 0, first = 1;
  int get count => _ids.length;
  // 删除后只重排默认标题。正文、动画和改名继续使用原 ID。
  int ordinal(int id) => _ids.indexOf(id) + 1;
  List<int> get visible => _ids.skip(first - 1).take(capacity).toList();
  // 接库的窗口直接使用持久 ID，屏幕上的第一、第二个位置只决定排版。
  void sync(Iterable<int> ids, int? focused) {
    _ids
      ..clear()
      ..addAll(ids);
    first = first.clamp(1, math.max(1, count - capacity + 1));
    if (_ids.isEmpty) {
      selected = 0;
    } else {
      select(
        focused != null && _ids.contains(focused)
            ? focused
            : _ids.contains(selected)
            ? selected
            : _ids.last,
      );
    }
  }

  int append() {
    _ids.add(++_next);
    select(_next);
    return _next;
  }

  void select(int id) {
    final at = ordinal(id);
    if (at == 0) return;
    selected = id;
    if (at < first) first = at;
    if (at >= first + capacity) first = at - capacity + 1;
  }

  void move(int delta) {
    final at = _ids.indexOf(selected) + delta;
    if (at >= 0 && at < count) select(_ids[at]);
  }

  void remove(int id) {
    final at = _ids.indexOf(id);
    if (at < 0) return;
    _ids.removeAt(at);
    first = first.clamp(1, math.max(1, count - capacity + 1));
    if (count == 0) {
      selected = 0;
    } else {
      select(selected == id ? _ids[math.min(at, count - 1)] : selected);
    }
  }
}

class Book {
  Iterable<(int, BranchId)> get placements sync* {
    for (final (slot, c) in chapters.visible.indexed) {
      yield (slot, (c, 0));
      for (final (j, sec) in sectionsOf(c).visible.indexed) {
        yield (2 + slot * 2 + j, (c, sec));
      }
    }
  }

  final chapters = BookWindow(2);
  final _sections = <int, BookWindow>{};
  BookWindow? get sections => _sections[chapters.selected];
  BookWindow sectionsOf(int chapter) => _sections[chapter]!;
  void syncChapters(Iterable<int> ids, int? focused) {
    final current = ids.toSet();
    chapters.sync(current, focused);
    _sections.removeWhere((id, _) => !current.contains(id));
    for (final id in current) {
      _sections.putIfAbsent(id, () => BookWindow(2));
    }
  }

  void moveSections(int owner, int delta) {
    chapters.select(owner);
    sectionsOf(owner).move(delta);
  }

  BranchId addChapter() {
    final id = chapters.append();
    _sections[id] = BookWindow(2);
    return (id, 0);
  }

  void remove(BranchId id) {
    if (id.$2 == 0) {
      chapters.remove(id.$1);
      _sections.remove(id.$1);
    } else {
      _sections[id.$1]?.remove(id.$2);
    }
  }

  BranchId? addSection() {
    final window = sections;
    return window == null ? null : (chapters.selected, window.append());
  }
}
