import 'package:flutter/material.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';

void main() {
  final view = switch (Uri.base.queryParameters['view'] ??
      const String.fromEnvironment('TREE_FIDELITY_VIEW')) {
    'reading' => FidelityReadingView.lowerPair,
    'upper-chapter' => FidelityReadingView.upperChapter,
    'upper-section' => FidelityReadingView.upperSection,
    _ => null,
  };
  final background = switch (Uri.base.queryParameters['background']) {
    'black' => const Color(0xFF000000),
    'white' => const Color(0xFFFFFFFF),
    _ => const Color(0xFFF5EAD0),
  };
  final comparison = Uri.base.queryParameters['compare'];
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: IllustratedArtTree(
          manifest: 'tree_fidelity_candidate/tree_art.json',
          readingView: view,
          backgroundColor: background,
          compareTree: comparison != null,
          debugOverlay:
              Uri.base.queryParameters['debug'] == 'on' ||
              const bool.fromEnvironment('TREE_FIDELITY_DEBUG_OVERLAY'),
          showRootGlow:
              Uri.base.queryParameters['glow'] == 'on' ||
              const bool.fromEnvironment('TREE_FIDELITY_ROOT_GLOW'),
          referenceAsset: comparison == 'master'
              ? 'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png'
              : null,
        ),
      ),
    ),
  );
}
