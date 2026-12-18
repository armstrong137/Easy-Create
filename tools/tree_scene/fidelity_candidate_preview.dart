import 'package:flutter/material.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';

import 'fidelity_candidate_query_native.dart'
    if (dart.library.js_interop) 'fidelity_candidate_query_web.dart';

void main() {
  final query = fidelityCandidateQuery();
  final age = switch (query['age'] ??
      const String.fromEnvironment('TREE_FIDELITY_AGE')) {
    '0' || 'seedling' => 'seedling',
    '0.42' || 'middle' => 'middle',
    _ => 'mature',
  };
  final view = switch (query['view'] ??
      const String.fromEnvironment('TREE_FIDELITY_VIEW')) {
    'reading' => FidelityReadingView.lowerPair,
    'upper-chapter' => FidelityReadingView.upperChapter,
    'upper-section' => FidelityReadingView.upperSection,
    _ => null,
  };
  final background = switch (query['background']) {
    'black' => const Color(0xFF000000),
    'white' => const Color(0xFFFFFFFF),
    _ => const Color(0xFFF5EAD0),
  };
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: FidelityCandidatePreview(
        branchStudy: const bool.fromEnvironment('TREE_FIDELITY_BRANCH_STUDY'),
        age: age,
        view: view,
        background: background,
        comparison: query['compare'],
        bundledMasters: const bool.fromEnvironment(
          'TREE_FIDELITY_BUNDLED_MASTERS',
        ),
        controls:
            query['controls'] == 'on' ||
            const bool.fromEnvironment('TREE_FIDELITY_REVIEW_CONTROLS'),
        debugOverlay:
            query['debug'] == 'on' ||
            const bool.fromEnvironment('TREE_FIDELITY_DEBUG_OVERLAY'),
        showRootGlow:
            query['glow'] == 'on' ||
            const bool.fromEnvironment('TREE_FIDELITY_ROOT_GLOW'),
      ),
    ),
  );
}

class FidelityCandidatePreview extends StatefulWidget {
  const FidelityCandidatePreview({
    this.branchStudy = false,
    this.age = 'mature',
    this.view,
    this.background = const Color(0xFFF5EAD0),
    this.comparison,
    this.bundledMasters = false,
    this.controls = false,
    this.debugOverlay = false,
    this.showRootGlow = false,
    super.key,
  });

  final String age;
  final bool branchStudy;
  final FidelityReadingView? view;
  final Color background;
  final String? comparison;
  final bool bundledMasters;
  final bool controls;
  final bool debugOverlay;
  final bool showRootGlow;

  @override
  State<FidelityCandidatePreview> createState() =>
      _FidelityCandidatePreviewState();
}

class _FidelityCandidatePreviewState extends State<FidelityCandidatePreview> {
  late String _age = widget.age;
  late FidelityReadingView? _view = widget.view;
  late Color _background = widget.background;
  late String? _comparison = widget.comparison;
  bool _branches = false;
  bool _airy = false;
  bool _soil = false;

  Future<void> _selectShot() async {
    final shot =
        await showDialog<
          ({
            String age,
            FidelityReadingView? view,
            Color background,
            bool branches,
          })
        >(
          context: context,
          builder: (context) => SimpleDialog(
            title: const Text('魔树复验镜头'),
            children: [
              if (widget.branchStudy && _age != 'seedling')
                SimpleDialogOption(
                  onPressed: () {
                    Navigator.pop(context);
                    setState(() {
                      _branches = !_branches;
                      _airy = false;
                      _soil = false;
                      _view = FidelityReadingView.lowerPair;
                      _comparison = null;
                    });
                  },
                  child: Text(_branches ? '恢复标准阅读' : '承托构图对照'),
                ),
              if (_branches && _age == 'mature')
                SimpleDialogOption(
                  onPressed: () {
                    Navigator.pop(context);
                    setState(() {
                      _airy = !_airy;
                      _soil = false;
                      _comparison = null;
                    });
                  },
                  child: Text(_airy ? '恢复原冠' : '双冠疏枝对照'),
                ),
              if (_airy)
                SimpleDialogOption(
                  onPressed: () {
                    Navigator.pop(context);
                    setState(() {
                      _soil = !_soil;
                      _comparison = null;
                    });
                  },
                  child: Text(_soil ? '恢复双冠' : '根盘碎土对照'),
                ),
              if (widget.bundledMasters)
                for (final (mode, label) in [
                  ('master', '母稿直绘'),
                  ('layers', '分层树体'),
                  (null, '完整场景'),
                ])
                  SimpleDialogOption(
                    onPressed: () {
                      Navigator.pop(context);
                      setState(() => _comparison = mode);
                    },
                    child: Text(label),
                  ),
              for (final (age, name) in [
                ('seedling', '幼苗'),
                ('middle', '中龄'),
                ('mature', '成熟'),
              ])
                for (final (view, label) in [
                  (null, '全景'),
                  if (age != 'seedling') ...[
                    (FidelityReadingView.lowerPair, '自适应阅读'),
                    (FidelityReadingView.upperChapter, '上方章牌'),
                    (FidelityReadingView.upperSection, '上方节牌'),
                  ],
                ])
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, (
                      age: age,
                      view: view,
                      branches: false,
                      background: _background,
                    )),
                    child: Text('$name · $label'),
                  ),
              for (final (label, color) in [
                ('羊皮纸底', const Color(0xFFF5EAD0)),
                ('黑底', Colors.black),
                ('白底', Colors.white),
              ])
                SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, (
                    age: _age,
                    view: _view,
                    branches: _branches,
                    background: color,
                  )),
                  child: Text(label),
                ),
            ],
          ),
        );
    if (!mounted || shot == null) return;
    setState(() {
      _branches = shot.branches;
      if (!_branches) _airy = false;
      if (!_airy) _soil = false;
      _age = shot.age;
      _view = shot.view;
      _background = shot.background;
    });
  }

  @override
  Widget build(BuildContext context) {
    final file = _soil
        ? 'tree_soil.json'
        : _airy
        ? 'tree_airy.json'
        : _branches
        ? 'tree_branches.json'
        : 'tree_art.json';
    final tree = IllustratedArtTree(
      onOpen: widget.controls
          ? (id) {
              final title = const {
                'chapter-a': '第一章',
                'chapter-b': '第二章',
                'section-a': '第一节',
                'section-b': '第二节',
              }[id];
              ScaffoldMessenger.of(context)
                ..removeCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(
                    content: Text('命中 $title（$id）'),
                    duration: const Duration(seconds: 1),
                  ),
                );
            }
          : null,
      manifest: switch (_age) {
        'seedling' => 'tree_fidelity_seedling/tree_art.json',
        'middle' => 'tree_fidelity_middle/$file',
        _ => 'tree_fidelity_candidate/$file',
      },
      readingView: _age == 'seedling' ? null : _view,
      backgroundColor: _background,
      compareTree: _comparison != null,
      activePlaques: const {'chapter-b', 'section-b'},
      debugOverlay: widget.debugOverlay,
      showRootGlow: widget.showRootGlow,
      referenceAsset: _comparison == 'master'
          ? switch (_age) {
              'seedling' when widget.bundledMasters =>
                'tree_fidelity_seedling/age-base.png',
              'middle' when widget.bundledMasters =>
                'tree_fidelity_middle/master.png',
              'mature' when widget.bundledMasters =>
                'tree_fidelity_candidate/master.png',
              'mature' => const String.fromEnvironment(
                'TREE_FIDELITY_REFERENCE_ASSET',
                defaultValue:
                    'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png',
              ),
              'middle'
                  when const bool.hasEnvironment(
                    'TREE_FIDELITY_MIDDLE_REFERENCE_ASSET',
                  ) =>
                const String.fromEnvironment(
                  'TREE_FIDELITY_MIDDLE_REFERENCE_ASSET',
                ),
              _ => null,
            }
          : null,
    );
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: widget.controls
            ? GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: _selectShot,
                child: tree,
              )
            : tree,
      ),
    );
  }
}
