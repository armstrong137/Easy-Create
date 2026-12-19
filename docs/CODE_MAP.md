# 代码地图（CODE MAP）

> ⚠️ 本文件由 `scripts/update_code_map.sh` 自动生成，请勿手工编辑。
> 生成时间：2026-12-19 18:10:13　对应提交：a068f8a7 之后的工作区状态

## 一、索引状态

```

CodeGraph Status

Project: C:\Users\Armstrong\Desktop\Easy Create

Index Statistics:
  Files:     385
  Nodes:     10,180
  Edges:     34,613
  DB Size:   46.93 MB
  Backend:   node:sqlite - built-in (full WAL)
  Journal:   wal

Nodes by Kind:
  function        2,207
  constant        2,108
  method          2,082
  import          1,722
  variable        1,023
  class           591
  file            376
  enum_member     39
  type_alias      21
  enum            9
  namespace       2

Files by Language:
  dart            199
  javascript      129
  python          28
  kotlin          8
  xml             6
  yaml            5
  properties      4
  swift           3
  typescript      2
  c               1

[OK] Index is up to date

```

## 二、项目文件结构（含符号统计）

```

Project Structure (385 files):

|-- .agents
|   `-- skills
|       |-- brainstorming
|       |   `-- scripts
|       |       |-- helper.js (javascript, 9 symbols)
|       |       `-- server.cjs (javascript, 75 symbols)
|       |-- systematic-debugging
|       |   `-- condition-based-waiting-example.ts (typescript, 6 symbols)
|       `-- writing-skills
|           `-- render-graphs.js (javascript, 8 symbols)
|-- .claude
|   `-- skills
|       |-- brainstorming
|       |   `-- scripts
|       |       |-- helper.js (javascript, 9 symbols)
|       |       `-- server.cjs (javascript, 75 symbols)
|       |-- systematic-debugging
|       |   `-- condition-based-waiting-example.ts (typescript, 6 symbols)
|       `-- writing-skills
|           `-- render-graphs.js (javascript, 8 symbols)
|-- 电脑迁移包
|   `-- 收集迁移资料.py (python, 38 symbols)
|-- android
|   |-- app
|   |   |-- src
|   |   |   |-- debug
|   |   |   |   `-- AndroidManifest.xml (xml, 1 symbols)
|   |   |   |-- main
|   |   |   |   |-- kotlin
|   |   |   |   |   `-- com
|   |   |   |   |       `-- easycreate
|   |   |   |   |           `-- novel_app
|   |   |   |   |               `-- MainActivity.kt (kotlin, 4 symbols)
|   |   |   |   `-- AndroidManifest.xml (xml, 1 symbols)
|   |   |   `-- profile
|   |   |       `-- AndroidManifest.xml (xml, 1 symbols)
|   |   `-- build.gradle.kts (kotlin, 1 symbols)
|   |-- gradle
|   |   `-- wrapper
|   |       `-- gradle-wrapper.properties (properties, 0 symbols)
|   |-- build.gradle.kts (kotlin, 2 symbols)
|   |-- gradle.properties (properties, 0 symbols)
|   `-- settings.gradle.kts (kotlin, 1 symbols)
|-- assets
|   `-- planet_scene
|       `-- three.min.js (javascript, 1680 symbols)
|-- docs
|   `-- Reports
|       `-- Codex
|           `-- 二维保真执行
|               |-- wide-v77
|               |   `-- measure.cjs (javascript, 10 symbols)
|               `-- wide-v78
|                   `-- measure.cjs (javascript, 11 symbols)
|-- experiments
|   `-- planet_3d_demo
|       |-- android
|       |   |-- app
|       |   |   |-- src
|       |   |   |   |-- debug
|       |   |   |   |   `-- AndroidManifest.xml (xml, 1 symbols)
|       |   |   |   |-- main
|       |   |   |   |   |-- kotlin
|       |   |   |   |   |   `-- com
|       |   |   |   |   |       `-- example
|       |   |   |   |   |           `-- planet_3d_demo
|       |   |   |   |   |               `-- MainActivity.kt (kotlin, 4 symbols)
|       |   |   |   |   `-- AndroidManifest.xml (xml, 1 symbols)
|       |   |   |   `-- profile
|       |   |   |       `-- AndroidManifest.xml (xml, 1 symbols)
|       |   |   `-- build.gradle.kts (kotlin, 1 symbols)
|       |   |-- gradle
|       |   |   `-- wrapper
|       |   |       `-- gradle-wrapper.properties (properties, 0 symbols)
|       |   |-- build.gradle.kts (kotlin, 2 symbols)
|       |   |-- gradle.properties (properties, 0 symbols)
|       |   `-- settings.gradle.kts (kotlin, 1 symbols)
|       |-- assets
|       |   `-- web
|       |       |-- OrbitControls.js (javascript, 48 symbols)
|       |       `-- three.min.js (javascript, 1680 symbols)
|       |-- lib
|       |   `-- main.dart (dart, 19 symbols)
|       |-- analysis_options.yaml (yaml, 0 symbols)
|       `-- pubspec.yaml (yaml, 0 symbols)
|-- ios
|   |-- Runner
|   |   |-- AppDelegate.swift (swift, 6 symbols)
|   |   |-- Runner-Bridging-Header.h (c, 1 symbols)
|   |   `-- SceneDelegate.swift (swift, 4 symbols)
|   `-- RunnerTests
|       `-- RunnerTests.swift (swift, 6 symbols)
|-- lib
|   |-- core
|   |   |-- app_keys.dart (dart, 4 symbols)
|   |   |-- carpet_constants.dart (dart, 10 symbols)
|   |   |-- chinese_numbers.dart (dart, 5 symbols)
|   |   |-- content_font.dart (dart, 9 symbols)
|   |   |-- creative_energy.dart (dart, 15 symbols)
|   |   |-- planet_constants.dart (dart, 4 symbols)
|   |   |-- spin_inertia.dart (dart, 9 symbols)
|   |   `-- startup_focus_binding.dart (dart, 7 symbols)
|   |-- data
|   |   |-- database
|   |   |   |-- app_database.dart (dart, 11 symbols)
|   |   |   |-- app_database.g.dart (dart, 247 symbols)
|   |   |   `-- tables.dart (dart, 26 symbols)
|   |   |-- repositories
|   |   |   |-- inspiration_repository.dart (dart, 15 symbols)
|   |   |   `-- novel_repository.dart (dart, 27 symbols)
|   |   `-- providers.dart (dart, 8 symbols)
|   |-- domain
|   |   `-- entities
|   |       `-- outline_chapter.dart (dart, 3 symbols)
|   |-- presentation
|   |   |-- home
|   |   |   |-- planet_scene
|   |   |   |   |-- planet_scene_io.dart (dart, 18 symbols)
|   |   |   |   |-- planet_scene_web.dart (dart, 19 symbols)
|   |   |   |   |-- planet_scene.dart (dart, 6 symbols)
|   |   |   |   `-- scene_server.dart (dart, 11 symbols)
|   |   |   |-- home_page.dart (dart, 99 symbols)
|   |   |   |-- orbiting_inspirations.dart (dart, 20 symbols)
|   |   |   |-- planet_view.dart (dart, 19 symbols)
|   |   |   |-- saturn_rings_painter.dart (dart, 12 symbols)
|   |   |   |-- starfield_motion.dart (dart, 7 symbols)
|   |   |   `-- starfield.dart (dart, 31 symbols)
|   |   |-- outline
|   |   |   |-- tree_scene
|   |   |   |   |-- fidelity
|   |   |   |   |   |-- fidelity_book_growth.dart (dart, 30 symbols)
|   |   |   |   |   |-- fidelity_bough.dart (dart, 27 symbols)
|   |   |   |   |   |-- fidelity_canopy.dart (dart, 12 symbols)
|   |   |   |   |   |-- fidelity_growth.dart (dart, 37 symbols)
|   |   |   |   |   |-- fidelity_late.dart (dart, 27 symbols)
|   |   |   |   |   |-- fidelity_live_crown.dart (dart, 13 symbols)
|   |   |   |   |   |-- fidelity_outline_reading.dart (dart, 22 symbols)
|   |   |   |   |   |-- fidelity_reading_probe.dart (dart, 11 symbols)
|   |   |   |   |   |-- fidelity_resources.dart (dart, 21 symbols)
|   |   |   |   |   |-- fidelity_sapling.dart (dart, 22 symbols)
|   |   |   |   |   `-- fidelity_twigs.dart (dart, 21 symbols)
|   |   |   |   |-- illustrated_art_asset.dart (dart, 86 symbols)
|   |   |   |   |-- illustrated_art_tree.dart (dart, 37 symbols)
|   |   |   |   |-- illustrated_tree_camera_layout.dart (dart, 15 symbols)
|   |   |   |   |-- illustrated_tree_growth.dart (dart, 7 symbols)
|   |   |   |   |-- illustrated_tree_scene.dart (dart, 36 symbols)
|   |   |   |   |-- illustrated_tree_trunk.dart (dart, 10 symbols)
|   |   |   |   |-- illustrated_tree_viewport.dart (dart, 10 symbols)
|   |   |   |   |-- organic_bark.dart (dart, 4 symbols)
|   |   |   |   |-- organic_branch.dart (dart, 23 symbols)
|   |   |   |   |-- organic_tree_camera_layout.dart (dart, 26 symbols)
|   |   |   |   |-- organic_tree_canopy.dart (dart, 11 symbols)
|   |   |   |   |-- organic_tree_projection.dart (dart, 8 symbols)
|   |   |   |   |-- organic_tree_study.dart (dart, 48 symbols)
|   |   |   |   |-- organic_tree.dart (dart, 14 symbols)
|   |   |   |   |-- sapling_plaque.dart (dart, 5 symbols)
|   |   |   |   |-- tree_scene_controller.dart (dart, 51 symbols)
|   |   |   |   |-- tree_scene_gestures.dart (dart, 17 symbols)
|   |   |   |   |-- tree_scene_io.dart (dart, 18 symbols)
|   |   |   |   |-- tree_scene_protocol.dart (dart, 12 symbols)
|   |   |   |   |-- tree_scene_snapshot.dart (dart, 25 symbols)
|   |   |   |   |-- tree_scene_web.dart (dart, 19 symbols)
|   |   |   |   |-- tree_scene.dart (dart, 2 symbols)
|   |   |   |   `-- tree_standin.dart (dart, 7 symbols)
|   |   |   |-- label_layout.dart (dart, 2 symbols)
|   |   |   |-- magic_carpet.dart (dart, 69 symbols)
|   |   |   |-- outline_controller.dart (dart, 34 symbols)
|   |   |   |-- outline_page.dart (dart, 102 symbols)
|   |   |   `-- scroll_carpet.dart (dart, 38 symbols)
|   |   |-- section
|   |   |   |-- card_deck_sheet.dart (dart, 20 symbols)
|   |   |   |-- card_editor_page.dart (dart, 35 symbols)
|   |   |   |-- inspiration_card.dart (dart, 11 symbols)
|   |   |   `-- section_page.dart (dart, 31 symbols)
|   |   |-- settings
|   |   |   `-- settings_page.dart (dart, 14 symbols)
|   |   `-- shared
|   |       |-- quick_capture
|   |       |   |-- capture_button_prefs.dart (dart, 9 symbols)
|   |       |   |-- capture_save.dart (dart, 8 symbols)
|   |       |   |-- capture_sheet_style.dart (dart, 12 symbols)
|   |       |   |-- quick_capture_layer.dart (dart, 27 symbols)
|   |       |   |-- speech_service.dart (dart, 9 symbols)
|   |       |   |-- text_capture_sheet.dart (dart, 11 symbols)
|   |       |   `-- voice_capture_sheet.dart (dart, 18 symbols)
|   |       |-- soft_toast.dart (dart, 11 symbols)
|   |       `-- title_save_dialog.dart (dart, 9 symbols)
|   `-- main.dart (dart, 19 symbols)
|-- scripts
|   |-- tests
|   |   `-- test_validate_magic_tree_art_package.py (python, 16 symbols)
|   |-- build_magic_tree_art_asset.py (python, 37 symbols)
|   |-- build_magic_tree_blender.py (python, 47 symbols)
|   |-- capture_standins.py (python, 11 symbols)
|   |-- e2e_probe.dart (dart, 12 symbols)
|   |-- export_magic_tree.py (python, 14 symbols)
|   |-- generate_magic_tree_pbr.py (python, 12 symbols)
|   |-- optimize_magic_tree_glb.py (python, 16 symbols)
|   |-- preview_delivery.dart (dart, 4 symbols)
|   |-- refine_magic_tree_blend.py (python, 23 symbols)
|   |-- render_magic_tree_art_previews.py (python, 19 symbols)
|   |-- serve_web.dart (dart, 5 symbols)
|   |-- square_standins.py (python, 11 symbols)
|   |-- validate_magic_tree_3d.py (python, 17 symbols)
|   |-- validate_magic_tree_art_package.py (python, 16 symbols)
|   |-- validate_magic_tree_visuals.py (python, 34 symbols)
|   `-- verify_illustrated_tree_growth.dart (dart, 5 symbols)
|-- test
|   |-- core
|   |   |-- chinese_numbers_test.dart (dart, 4 symbols)
|   |   |-- content_font_test.dart (dart, 5 symbols)
|   |   |-- creative_energy_test.dart (dart, 4 symbols)
|   |   |-- spin_inertia_test.dart (dart, 7 symbols)
|   |   `-- startup_focus_binding_test.dart (dart, 9 symbols)
|   |-- data
|   |   |-- app_database_config_test.dart (dart, 4 symbols)
|   |   |-- repositories_test.dart (dart, 9 symbols)
|   |   `-- repository_reopen_test.dart (dart, 8 symbols)
|   |-- presentation
|   |   |-- editor_save_test.dart (dart, 20 symbols)
|   |   |-- fidelity_delivery_test.dart (dart, 32 symbols)
|   |   |-- fidelity_frame_birth_test.dart (dart, 9 symbols)
|   |   |-- fidelity_loading_test.dart (dart, 4 symbols)
|   |   |-- home_loading_regression_test.dart (dart, 10 symbols)
|   |   |-- home_page_test.dart (dart, 21 symbols)
|   |   |-- illustrated_art_asset_test.dart (dart, 25 symbols)
|   |   |-- illustrated_art_fidelity_test.dart (dart, 19 symbols)
|   |   |-- illustrated_art_layer_rest_test.dart (dart, 13 symbols)
|   |   |-- illustrated_art_plaque_aperture_test.dart (dart, 10 symbols)
|   |   |-- illustrated_art_static_scene_test.dart (dart, 14 symbols)
|   |   |-- illustrated_branch_hit_region_test.dart (dart, 5 symbols)
|   |   |-- illustrated_tree_camera_layout_test.dart (dart, 5 symbols)
|   |   |-- illustrated_tree_trunk_test.dart (dart, 12 symbols)
|   |   |-- illustrated_tree_viewport_test.dart (dart, 24 symbols)
|   |   |-- magic_carpet_test.dart (dart, 18 symbols)
|   |   |-- orbiting_inspirations_test.dart (dart, 11 symbols)
|   |   |-- organic_branch_test.dart (dart, 8 symbols)
|   |   |-- organic_leaf_crop_test.dart (dart, 10 symbols)
|   |   |-- organic_tree_camera_layout_test.dart (dart, 7 symbols)
|   |   |-- organic_tree_projection_test.dart (dart, 6 symbols)
|   |   |-- organic_tree_study_test.dart (dart, 14 symbols)
|   |   |-- organic_tree_test.dart (dart, 27 symbols)
|   |   |-- outline_controller_test.dart (dart, 10 symbols)
|   |   |-- outline_page_test.dart (dart, 40 symbols)
|   |   |-- planet_scene_touch_config_test.dart (dart, 8 symbols)
|   |   |-- planet_scene_visibility.test.mjs (javascript, 7 symbols)
|   |   |-- quick_capture_test.dart (dart, 24 symbols)
|   |   |-- realtime_tree_single_path_test.dart (dart, 4 symbols)
|   |   |-- sapling_plaque_test.dart (dart, 5 symbols)
|   |   |-- section_page_test.dart (dart, 24 symbols)
|   |   |-- starfield_motion_test.dart (dart, 6 symbols)
|   |   |-- starfield_test.dart (dart, 7 symbols)
|   |   |-- title_save_dialog_test.dart (dart, 6 symbols)
|   |   |-- tree_scene_asset_test.dart (dart, 8 symbols)
|   |   |-- tree_scene_browser_test.dart (dart, 5 symbols)
|   |   |-- tree_scene_controller_test.dart (dart, 6 symbols)
|   |   |-- tree_scene_gestures_test.dart (dart, 4 symbols)
|   |   |-- tree_scene_protocol_test.dart (dart, 5 symbols)
|   |   |-- tree_scene_snapshot_test.dart (dart, 8 symbols)
|   |   |-- tree_scene_web_fallback_test.dart (dart, 4 symbols)
|   |   |-- tree_standin_test.dart (dart, 7 symbols)
|   |   `-- voice_capture_test.dart (dart, 22 symbols)
|   |-- tools
|   |   `-- web_serve_test.dart (dart, 6 symbols)
|   |-- fidelity_chapter_address_test.dart (dart, 7 symbols)
|   |-- fidelity_chapter_art_test.dart (dart, 7 symbols)
|   `-- test_validate_magic_tree_visuals.py (python, 20 symbols)
|-- tool
|   |-- crop_sprite.dart (dart, 4 symbols)
|   |-- knockout_bg.dart (dart, 4 symbols)
|   |-- planet_texture_gen.dart (dart, 18 symbols)
|   |-- probe_alpha.dart (dart, 4 symbols)
|   `-- stage_convert.dart (dart, 4 symbols)
|-- tools
|   `-- tree_scene
|       |-- rectification
|       |   |-- authored_surface_proof.py (python, 93 symbols)
|       |   |-- authored_whole_control.py (python, 15 symbols)
|       |   |-- bake_volume_material.py (python, 10 symbols)
|       |   |-- branch_development_proof.py (python, 132 symbols)
|       |   |-- continuous_core_proof.py (python, 57 symbols)
|       |   |-- contour_cage_proof.py (python, 102 symbols)
|       |   |-- development_tree_proof.py (python, 79 symbols)
|       |   |-- export_volume_mesh.py (python, 6 symbols)
|       |   |-- illustrated_fork_proof.py (python, 55 symbols)
|       |   |-- illustrated_whole_proof.py (python, 57 symbols)
|       |   |-- inspect_source.py (python, 9 symbols)
|       |   |-- scene.mjs (javascript, 42 symbols)
|       |   |-- volume_proof.py (python, 91 symbols)
|       |   `-- whole_tree_spec.py (python, 7 symbols)
|       |-- scripts
|       |   |-- audit-branch-development.mjs (javascript, 42 symbols)
|       |   |-- audit-cage-attachments.mjs (javascript, 31 symbols)
|       |   |-- audit-cage-intervals.mjs (javascript, 38 symbols)
|       |   |-- audit-cage-intervals.test.mjs (javascript, 8 symbols)
|       |   |-- audit-core-deformation.mjs (javascript, 39 symbols)
|       |   |-- audit-current-fidelity-landmarks.mjs (javascript, 11 symbols)
|       |   |-- audit-current-fidelity-layers.mjs (javascript, 28 symbols)
|       |   |-- audit-development-tree.mjs (javascript, 56 symbols)
|       |   |-- audit-fidelity-age-landmarks.mjs (javascript, 14 symbols)
|       |   |-- audit-fidelity-art.mjs (javascript, 14 symbols)
|       |   |-- audit-fidelity-art.test.mjs (javascript, 17 symbols)
|       |   |-- audit-fidelity-combined-openings.mjs (javascript, 23 symbols)
|       |   |-- audit-fidelity-crown-removal.mjs (javascript, 45 symbols)
|       |   |-- audit-fidelity-hidden-layout.mjs (javascript, 16 symbols)
|       |   |-- audit-fidelity-middle-canopy-joints.mjs (javascript, 27 symbols)
|       |   |-- audit-reference-apertures.mjs (javascript, 38 symbols)
|       |   |-- audit-reference-sources.mjs (javascript, 15 symbols)
|       |   |-- audit-root-collar-registration.mjs (javascript, 43 symbols)
|       |   |-- audit-shared-bark-chart.mjs (javascript, 30 symbols)
|       |   |-- audit-volume-uv.mjs (javascript, 23 symbols)
|       |   |-- build-hierarchical-bark-branch.mjs (javascript, 69 symbols)
|       |   |-- build-native-seedling.mjs (javascript, 43 symbols)
|       |   |-- build-reference-wood-skin.mjs (javascript, 62 symbols)
|       |   |-- build-rooted-bark-body.mjs (javascript, 82 symbols)
|       |   |-- build-shared-atlas-tree.mjs (javascript, 73 symbols)
|       |   |-- build.mjs (javascript, 10 symbols)
|       |   |-- canvaskit-path-compat.test.mjs (javascript, 10 symbols)
|       |   |-- capture-authored-growth.mjs (javascript, 17 symbols)
|       |   |-- capture-fidelity-android-shot.mjs (javascript, 18 symbols)
|       |   |-- capture-fidelity-candidate-web.mjs (javascript, 67 symbols)
|       |   |-- capture-fidelity-current-root-web.mjs (javascript, 56 symbols)
|       |   |-- capture-fidelity-probe.mjs (javascript, 63 symbols)
|       |   |-- capture-rectification.mjs (javascript, 16 symbols)
|       |   |-- capture-state.mjs (javascript, 14 symbols)
|       |   |-- capture-volume-2d.mjs (javascript, 61 symbols)
|       |   |-- check-browser.mjs (javascript, 22 symbols)
|       |   |-- check-illustrated-outline.mjs (javascript, 68 symbols)
|       |   |-- check-organic-tree.mjs (javascript, 15 symbols)
|       |   |-- check-startup.mjs (javascript, 23 symbols)
|       |   |-- compare-fidelity-png.mjs (javascript, 52 symbols)
|       |   |-- compare-fidelity-png.test.mjs (javascript, 15 symbols)
|       |   |-- continuous-tree-layout.mjs (javascript, 2 symbols)
|       |   |-- export-fidelity-bridge-study.mjs (javascript, 15 symbols)
|       |   |-- export-fidelity-bright-root-candidate.mjs (javascript, 43 symbols)
|       |   |-- export-fidelity-full-uv.mjs (javascript, 81 symbols)
|       |   |-- export-fidelity-lower-wood-detail.mjs (javascript, 14 symbols)
|       |   |-- export-fidelity-mature-side-roots.mjs (javascript, 20 symbols)
|       |   |-- export-fidelity-middle-rear-canopy-detail.mjs (javascript, 54 symbols)
|       |   |-- export-fidelity-middle-v3.mjs (javascript, 76 symbols)
|       |   |-- export-fidelity-reference-candidate.mjs (javascript, 83 symbols)
|       |   |-- export-fidelity-reference-candidate.test.mjs (javascript, 19 symbols)
|       |   |-- export-fidelity-reference-layers.mjs (javascript, 27 symbols)
|       |   |-- export-fidelity-root-material-candidate.mjs (javascript, 66 symbols)
|       |   |-- export-fidelity-root-neck-residual.mjs (javascript, 21 symbols)
|       |   |-- export-fidelity-static-candidate.mjs (javascript, 89 symbols)
|       |   |-- extract-reference-wood-sections.mjs (javascript, 11 symbols)
|       |   |-- fidelity-full-uv.pubspec.yaml (yaml, 0 symbols)
|       |   |-- inspect-illustrated-atlas.mjs (javascript, 31 symbols)
|       |   |-- prepare-live-crowns.mjs (javascript, 21 symbols)
|       |   |-- probe-bough-deformation.mjs (javascript, 10 symbols)
|       |   |-- probe-continuous-wood-field.mjs (javascript, 20 symbols)
|       |   |-- probe-depth-collar.mjs (javascript, 19 symbols)
|       |   |-- probe-fidelity-combined-tips.mjs (javascript, 31 symbols)
|       |   |-- probe-fidelity-current-root-partition.mjs (javascript, 111 symbols)
|       |   |-- probe-fidelity-drooping-tip.mjs (javascript, 20 symbols)
|       |   |-- probe-fidelity-middle-low-branch.mjs (javascript, 52 symbols)
|       |   |-- probe-fidelity-moving-root-detail.mjs (javascript, 19 symbols)
|       |   |-- probe-fidelity-plaque-mesh.mjs (javascript, 6 symbols)
|       |   |-- probe-fidelity-reading-pages.mjs (javascript, 28 symbols)
|       |   |-- probe-fidelity-root-axes.mjs (javascript, 50 symbols)
|       |   |-- probe-fidelity-root-strips.mjs (javascript, 35 symbols)
|       |   |-- probe-fidelity-static-detail.mjs (javascript, 64 symbols)
|       |   |-- probe-fidelity-visible-layers.mjs (javascript, 48 symbols)
|       |   |-- probe-root-collar-asset.mjs (javascript, 21 symbols)
|       |   |-- probe-root-sections.mjs (javascript, 7 symbols)
|       |   |-- probe-transported-bark.mjs (javascript, 33 symbols)
|       |   |-- raster-textured-triangle.mjs (javascript, 2 symbols)
|       |   |-- recover-fidelity-alpha.mjs (javascript, 10 symbols)
|       |   |-- render-branch-study.mjs (javascript, 21 symbols)
|       |   |-- render-reference-composition.mjs (javascript, 13 symbols)
|       |   |-- root-section-surface.mjs (javascript, 3 symbols)
|       |   |-- stage-fidelity-age-previews.mjs (javascript, 32 symbols)
|       |   |-- stage-fidelity-candidate.mjs (javascript, 7 symbols)
|       |   |-- stage-fidelity-ground-contact.mjs (javascript, 31 symbols)
|       |   |-- stage-fidelity-native-preview.mjs (javascript, 31 symbols)
|       |   |-- summarize-tree-cpu.mjs (javascript, 19 symbols)
|       |   |-- validate-gltf.mjs (javascript, 7 symbols)
|       |   `-- verify-workbench.mjs (javascript, 8 symbols)
|       |-- src
|       |   |-- BranchStudySurface.js (javascript, 4 symbols)
|       |   |-- BranchSystem.js (javascript, 28 symbols)
|       |   |-- CameraSystem.js (javascript, 13 symbols)
|       |   |-- GrowthProfile.js (javascript, 7 symbols)
|       |   |-- InteractionSystem.js (javascript, 10 symbols)
|       |   |-- LabelSystem.js (javascript, 17 symbols)
|       |   |-- LeafSystem.js (javascript, 14 symbols)
|       |   |-- MagicTreeScene.js (javascript, 38 symbols)
|       |   |-- main.js (javascript, 34 symbols)
|       |   |-- MutationPlayer.js (javascript, 2 symbols)
|       |   |-- protocol.js (javascript, 6 symbols)
|       |   |-- QualityManager.js (javascript, 13 symbols)
|       |   |-- SceneTimeline.js (javascript, 6 symbols)
|       |   |-- StartupDiagnostics.js (javascript, 4 symbols)
|       |   `-- TreeGrowthSystem.js (javascript, 14 symbols)
|       |-- test
|       |   |-- branch-study-surface.test.js (javascript, 5 symbols)
|       |   |-- branch-system.test.js (javascript, 9 symbols)
|       |   |-- camera-label.test.js (javascript, 8 symbols)
|       |   |-- fidelity-production-assets.test.js (javascript, 10 symbols)
|       |   |-- ground-integration.test.js (javascript, 4 symbols)
|       |   |-- leaf-system.test.js (javascript, 6 symbols)
|       |   |-- mutation-player.test.js (javascript, 5 symbols)
|       |   |-- protocol.test.js (javascript, 4 symbols)
|       |   |-- quality-manager.test.js (javascript, 4 symbols)
|       |   |-- startup-diagnostics.test.js (javascript, 4 symbols)
|       |   `-- tree-growth.test.js (javascript, 5 symbols)
|       |-- fidelity_airy_crown_test.dart (dart, 22 symbols)
|       |-- fidelity_book_growth.dart (dart, 2 symbols)
|       |-- fidelity_bough_test.dart (dart, 13 symbols)
|       |-- fidelity_bough.dart (dart, 2 symbols)
|       |-- fidelity_bridge_test.dart (dart, 11 symbols)
|       |-- fidelity_candidate_preview_test.dart (dart, 15 symbols)
|       |-- fidelity_candidate_preview.dart (dart, 11 symbols)
|       |-- fidelity_candidate_query_native.dart (dart, 2 symbols)
|       |-- fidelity_candidate_query_web.dart (dart, 2 symbols)
|       |-- fidelity_canopy_visibility_test.dart (dart, 9 symbols)
|       |-- fidelity_canopy.dart (dart, 2 symbols)
|       |-- fidelity_composition_test.dart (dart, 30 symbols)
|       |-- fidelity_current_review_safe_area_test.dart (dart, 9 symbols)
|       |-- fidelity_deep_reading_test.dart (dart, 21 symbols)
|       |-- fidelity_deep_reading.dart (dart, 9 symbols)
|       |-- fidelity_full_uv_test.dart (dart, 14 symbols)
|       |-- fidelity_growth_test.dart (dart, 8 symbols)
|       |-- fidelity_growth.dart (dart, 2 symbols)
|       |-- fidelity_isolated_windows_test.dart (dart, 9 symbols)
|       |-- fidelity_late_test.dart (dart, 57 symbols)
|       |-- fidelity_late.dart (dart, 2 symbols)
|       |-- fidelity_live_crown.dart (dart, 2 symbols)
|       |-- fidelity_live_outline_test.dart (dart, 47 symbols)
|       |-- fidelity_live_outline.dart (dart, 23 symbols)
|       |-- fidelity_live_preview_test.dart (dart, 10 symbols)
|       |-- fidelity_live_preview.dart (dart, 25 symbols)
|       |-- fidelity_live_rest_test.dart (dart, 10 symbols)
|       |-- fidelity_mesh_occlusion_test.dart (dart, 17 symbols)
|       |-- fidelity_native_reading_detail_test.dart (dart, 23 symbols)
|       |-- fidelity_open_trunk.dart (dart, 17 symbols)
|       |-- fidelity_outline_reading_test.dart (dart, 20 symbols)
|       |-- fidelity_outline_reading.dart (dart, 2 symbols)
|       |-- fidelity_paper_pixels_test.dart (dart, 21 symbols)
|       |-- fidelity_preview.dart (dart, 29 symbols)
|       |-- fidelity_reading_density_test.dart (dart, 17 symbols)
|       |-- fidelity_reading_probe_test.dart (dart, 18 symbols)
|       |-- fidelity_reading_probe.dart (dart, 2 symbols)
|       |-- fidelity_reference_detail_test.dart (dart, 11 symbols)
|       |-- fidelity_reference_rest_test.dart (dart, 10 symbols)
|       |-- fidelity_review_app_test.dart (dart, 78 symbols)
|       |-- fidelity_review_app.dart (dart, 47 symbols)
|       |-- fidelity_review_gestures_test.dart (dart, 11 symbols)
|       |-- fidelity_sapling_crown_test.dart (dart, 14 symbols)
|       |-- fidelity_sapling_test.dart (dart, 19 symbols)
|       |-- fidelity_sapling.dart (dart, 2 symbols)
|       |-- fidelity_seed_rest_test.dart (dart, 10 symbols)
|       |-- fidelity_titles_test.dart (dart, 17 symbols)
|       |-- fidelity_transparent_candidate_test.dart (dart, 7 symbols)
|       |-- fidelity_twigs_test.dart (dart, 23 symbols)
|       |-- fidelity_twigs.dart (dart, 2 symbols)
|       |-- fidelity_visible_support_test.dart (dart, 20 symbols)
|       |-- fidelity_wide_chapters_test.dart (dart, 27 symbols)
|       |-- fidelity_wide_crown_test.dart (dart, 23 symbols)
|       |-- fidelity_wide_rest_test.dart (dart, 48 symbols)
|       |-- organic_tree_preview.dart (dart, 12 symbols)
|       |-- seeded_outline_preview.dart (dart, 13 symbols)
|       `-- volume_mesh_preview.dart (dart, 38 symbols)
|-- web
|   |-- canvaskit_path_compat.mjs (javascript, 2 symbols)
|   |-- drift_worker.js (javascript, 666 symbols)
|   `-- flutter_bootstrap.js (javascript, 1 symbols)
|-- analysis_options.yaml (yaml, 0 symbols)
`-- pubspec.yaml (yaml, 0 symbols)

```

## 三、使用说明（给接力开发的智能体）

- 查看某符号的定义与调用链：`codegraph node <符号名>`
- 探索某功能区域：`codegraph explore "<自然语言描述>"`
- 修改前评估影响面：`codegraph impact <符号名>`
- 查找调用方 / 被调用方：`codegraph callers <符号名>` / `codegraph callees <符号名>`

详细工作流规则见 `.claude/skills/codegraph-map/SKILL.md`。
