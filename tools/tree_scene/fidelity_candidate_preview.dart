import 'package:flutter/material.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_asset.dart';
import 'package:novel_app/presentation/outline/tree_scene/illustrated_art_tree.dart';

void main() {
  final view = switch (Uri.base.queryParameters['view']) {
    'reading' => FidelityReadingView.lowerPair,
    'upper-chapter' => FidelityReadingView.upperChapter,
    'upper-section' => FidelityReadingView.upperSection,
    _ => null,
  };
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: IllustratedArtTree(
          manifest: 'tree_fidelity_candidate/tree_art.json',
          readingView: view,
        ),
      ),
    ),
  );
}
