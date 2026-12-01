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
  final manifest = switch (age) {
    'seedling' => 'tree_fidelity_seedling/tree_art.json',
    'middle' => 'tree_fidelity_middle/tree_art.json',
    _ => 'tree_fidelity_candidate/tree_art.json',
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
  final comparison = query['compare'];
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: IllustratedArtTree(
          manifest: manifest,
          readingView: age == 'seedling' ? null : view,
          backgroundColor: background,
          compareTree: comparison != null,
          debugOverlay:
              query['debug'] == 'on' ||
              const bool.fromEnvironment('TREE_FIDELITY_DEBUG_OVERLAY'),
          showRootGlow:
              query['glow'] == 'on' ||
              const bool.fromEnvironment('TREE_FIDELITY_ROOT_GLOW'),
          referenceAsset: comparison == 'master' && age == 'mature'
              ? 'assets/source/magic_tree/fidelity_v1/raw/mature-master-v2.png'
              : null,
        ),
      ),
    ),
  );
}
