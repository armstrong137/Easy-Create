part of 'home_page.dart';

const _ivory = Color(0xFFFAF6EC);
const _gold = Color(0xFFF3D9A2);
const _pine = Color(0xFF244E43);

/// 书架按真实作品 ID 回传，重名、过滤或排序变化都不会跳错书。
class _BookShelf extends ConsumerStatefulWidget {
  const _BookShelf({required this.currentId});
  final int currentId;

  @override
  ConsumerState<_BookShelf> createState() => _BookShelfState();
}

class _BookShelfState extends ConsumerState<_BookShelf> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(novelsProvider).value ?? const <Novel>[];
    final matches = books.indexed
        .where((row) => row.$2.title.toLowerCase().contains(_query))
        .toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.83,
        child: Material(
          color: _ivory,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
            top: false,
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 16, 10),
                  sliver: SliverToBoxAdapter(
                    child: Row(
                      children: [
                        Text('作品书架', style: _dlgStyle(size: 23, color: _pine)),
                        const Spacer(),
                        IconButton(
                          tooltip: '收起书架',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(
                            CupertinoIcons.xmark_circle_fill,
                            color: _pine,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  sliver: PinnedHeaderSliver(
                    child: ColoredBox(
                      color: _ivory,
                      child: CupertinoTextField(
                        key: const Key('检索书名'),
                        autofillHints: null,
                        placeholder: '搜索书名',
                        style: _dlgStyle(color: _pine),
                        placeholderStyle: _dlgStyle(
                          color: const Color(0xFF62736D),
                        ),
                        prefix: const Padding(
                          padding: EdgeInsets.only(left: 14),
                          child: Icon(
                            CupertinoIcons.search,
                            color: _pine,
                            size: 19,
                          ),
                        ),
                        clearButtonMode: OverlayVisibilityMode.editing,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAEAE0),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        onChanged: (s) =>
                            setState(() => _query = s.trim().toLowerCase()),
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) {
                          if (matches.length == 1) {
                            Navigator.pop(context, matches.single.$2.id);
                          }
                        },
                      ),
                    ),
                  ),
                ),
                if (matches.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text('没有找到这部作品', style: _dlgStyle(color: _pine)),
                      ),
                    ),
                  ),
                SliverList.builder(
                  itemCount: matches.length,
                  itemBuilder: (context, i) {
                    final (index, book) = matches[i];
                    final selected = book.id == widget.currentId;
                    return ListTile(
                      key: Key('选书_${book.id}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 22,
                      ),
                      minTileHeight: 66,
                      onTap: () => Navigator.pop(context, book.id),
                      leading: SizedBox.square(
                        dimension: 38,
                        child: ClipRect(
                          child: _PlanetStandIn(
                            diameter: 38,
                            planet: book.planet,
                          ),
                        ),
                      ),
                      title: Text(
                        book.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: contentTextStyle(
                          text: book.title,
                          fontSize: 18,
                          color: _pine,
                        ),
                      ),
                      trailing: selected
                          ? const Icon(
                              CupertinoIcons.bookmark_fill,
                              color: _pine,
                              size: 19,
                              semanticLabel: '当前作品',
                            )
                          : Text(
                              (index + 1).toString().padLeft(2, '0'),
                              style: _dlgStyle(
                                size: 14,
                                color: const Color(0xFF736852),
                              ),
                            ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ShelfAction extends StatelessWidget {
  const _ShelfAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return CupertinoButton(
      padding: EdgeInsets.zero,
      onPressed: onPressed,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0x88F3D9A2), width: .75),
          borderRadius: BorderRadius.circular(32),
          color: const Color(0xB31B3D37),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: _dlgStyle(size: 16, color: _gold)),
            const SizedBox(width: 10),
            const Icon(CupertinoIcons.arrow_right, color: _gold, size: 17),
          ],
        ),
      ),
    );
  }
}
