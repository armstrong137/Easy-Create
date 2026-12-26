# 代码地图（CODE MAP）

> ⚠️ 本文件由 `scripts/update_code_map.sh` 自动生成，请勿手工编辑。
> 生成时间：2026-12-26 21:34:30　对应提交：fd45d1c6 之后的工作区状态

## 一、索引状态

```

CodeGraph Status

Project: D:\EC-migration\ios-release

Index Statistics:
  Files:     202
  Nodes:     5,056
  Edges:     20,263
  DB Size:   22.49 MB
  Backend:   node:sqlite - built-in (full WAL)
  Journal:   wal

Nodes by Kind:
  method          1,608
  function        1,355
  import          1,084
  class           447
  constant        206
  file            198
  variable        91
  enum_member     31
  type_alias      28
  enum            8

Files by Language:
  dart            170
  python          15
  javascript      5
  kotlin          3
  swift           3
  yaml            3
  c               1
  properties      1
  xml             1

[OK] Index is up to date

```

## 二、项目文件结构（含符号统计）

```

Project Structure (202 files):

|-- .github
|   `-- workflows
|       `-- ios.yml (yaml, 0 symbols)
|-- android
|   |-- app
|   |   |-- src
|   |   |   `-- main
|   |   |       `-- AndroidManifest.xml (xml, 1 symbols)
|   |   `-- build.gradle.kts (kotlin, 1 symbols)
|   |-- build.gradle.kts (kotlin, 2 symbols)
|   |-- gradle.properties (properties, 0 symbols)
|   `-- settings.gradle.kts (kotlin, 1 symbols)
|-- assets
|   `-- planet_scene
|       `-- three.min.js (javascript, 1680 symbols)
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
|   |   |-- content_font.dart (dart, 10 symbols)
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
|   |   |   |-- book_shelf.dart (dart, 10 symbols)
|   |   |   |-- home_page.dart (dart, 100 symbols)
|   |   |   |-- orbiting_inspirations.dart (dart, 21 symbols)
|   |   |   |-- planet_view.dart (dart, 19 symbols)
|   |   |   |-- saturn_rings_painter.dart (dart, 12 symbols)
|   |   |   |-- star_chart.dart (dart, 6 symbols)
|   |   |   |-- starfield_motion.dart (dart, 7 symbols)
|   |   |   `-- starfield.dart (dart, 31 symbols)
|   |   |-- nightfall
|   |   |   |-- bottles.dart (dart, 33 symbols)
|   |   |   |-- chart.dart (dart, 20 symbols)
|   |   |   |-- cinema.dart (dart, 29 symbols)
|   |   |   |-- cut.dart (dart, 24 symbols)
|   |   |   |-- deck.dart (dart, 30 symbols)
|   |   |   |-- ink.dart (dart, 49 symbols)
|   |   |   |-- jacket.dart (dart, 9 symbols)
|   |   |   |-- palette.dart (dart, 14 symbols)
|   |   |   |-- reel.dart (dart, 14 symbols)
|   |   |   |-- return_to_night.dart (dart, 5 symbols)
|   |   |   `-- voyage.dart (dart, 57 symbols)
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
|   |   |   |   |-- illustrated_art_asset.dart (dart, 87 symbols)
|   |   |   |   |-- illustrated_art_tree.dart (dart, 37 symbols)
|   |   |   |   |-- illustrated_tree_camera_layout.dart (dart, 15 symbols)
|   |   |   |   |-- illustrated_tree_growth.dart (dart, 7 symbols)
|   |   |   |   |-- illustrated_tree_scene.dart (dart, 37 symbols)
|   |   |   |   |-- illustrated_tree_trunk.dart (dart, 10 symbols)
|   |   |   |   |-- illustrated_tree_viewport.dart (dart, 10 symbols)
|   |   |   |   |-- organic_bark.dart (dart, 4 symbols)
|   |   |   |   |-- organic_branch.dart (dart, 23 symbols)
|   |   |   |   |-- organic_tree_camera_layout.dart (dart, 26 symbols)
|   |   |   |   |-- organic_tree_canopy.dart (dart, 11 symbols)
|   |   |   |   |-- organic_tree_projection.dart (dart, 8 symbols)
|   |   |   |   |-- organic_tree_study.dart (dart, 48 symbols)
|   |   |   |   |-- organic_tree.dart (dart, 14 symbols)
|   |   |   |   |-- sapling_plaque.dart (dart, 6 symbols)
|   |   |   |   |-- tree_scene_controller.dart (dart, 51 symbols)
|   |   |   |   |-- tree_scene_gestures.dart (dart, 17 symbols)
|   |   |   |   |-- tree_scene_io.dart (dart, 18 symbols)
|   |   |   |   |-- tree_scene_protocol.dart (dart, 12 symbols)
|   |   |   |   |-- tree_scene_snapshot.dart (dart, 25 symbols)
|   |   |   |   |-- tree_scene_web.dart (dart, 19 symbols)
|   |   |   |   |-- tree_scene.dart (dart, 2 symbols)
|   |   |   |   `-- tree_standin.dart (dart, 7 symbols)
|   |   |   |-- label_layout.dart (dart, 2 symbols)
|   |   |   |-- magic_carpet.dart (dart, 78 symbols)
|   |   |   |-- manuscript.dart (dart, 41 symbols)
|   |   |   |-- outline_controller.dart (dart, 34 symbols)
|   |   |   |-- outline_page.dart (dart, 109 symbols)
|   |   |   `-- scroll_carpet.dart (dart, 43 symbols)
|   |   |-- section
|   |   |   |-- card_deck_sheet.dart (dart, 20 symbols)
|   |   |   |-- card_editor_page.dart (dart, 55 symbols)
|   |   |   |-- inspiration_card.dart (dart, 12 symbols)
|   |   |   `-- section_page.dart (dart, 39 symbols)
|   |   |-- settings
|   |   |   `-- settings_page.dart (dart, 17 symbols)
|   |   `-- shared
|   |       |-- quick_capture
|   |       |   |-- capture_button_prefs.dart (dart, 9 symbols)
|   |       |   |-- capture_save.dart (dart, 8 symbols)
|   |       |   |-- capture_sheet_style.dart (dart, 14 symbols)
|   |       |   |-- quick_capture_layer.dart (dart, 29 symbols)
|   |       |   |-- speech_service.dart (dart, 9 symbols)
|   |       |   |-- text_capture_sheet.dart (dart, 11 symbols)
|   |       |   `-- voice_capture_sheet.dart (dart, 18 symbols)
|   |       |-- paper_horizon.dart (dart, 8 symbols)
|   |       |-- soft_toast.dart (dart, 12 symbols)
|   |       `-- title_save_dialog.dart (dart, 9 symbols)
|   `-- main.dart (dart, 22 symbols)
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
|   |-- prepare_ios_library.py (python, 15 symbols)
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
|   |   |-- fidelity_delivery_test.dart (dart, 34 symbols)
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
|   |   |-- magic_carpet_test.dart (dart, 20 symbols)
|   |   |-- orbiting_inspirations_test.dart (dart, 11 symbols)
|   |   |-- organic_branch_test.dart (dart, 8 symbols)
|   |   |-- organic_leaf_crop_test.dart (dart, 10 symbols)
|   |   |-- organic_tree_camera_layout_test.dart (dart, 7 symbols)
|   |   |-- organic_tree_projection_test.dart (dart, 6 symbols)
|   |   |-- organic_tree_study_test.dart (dart, 14 symbols)
|   |   |-- organic_tree_test.dart (dart, 27 symbols)
|   |   |-- outline_controller_test.dart (dart, 10 symbols)
|   |   |-- outline_page_test.dart (dart, 42 symbols)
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
|   |-- bottles_v3_test.dart (dart, 18 symbols)
|   |-- chart_v3_test.dart (dart, 18 symbols)
|   |-- cinema_v3_test.dart (dart, 8 symbols)
|   |-- cut_v3_test.dart (dart, 16 symbols)
|   |-- fidelity_chapter_address_test.dart (dart, 7 symbols)
|   |-- fidelity_chapter_art_test.dart (dart, 7 symbols)
|   |-- ideas_v2_test.dart (dart, 23 symbols)
|   |-- ink_v3_test.dart (dart, 16 symbols)
|   |-- manuscript_v2_test.dart (dart, 22 symbols)
|   |-- shelf_v2_test.dart (dart, 18 symbols)
|   |-- test_validate_magic_tree_visuals.py (python, 20 symbols)
|   |-- voyage_v3_test.dart (dart, 19 symbols)
|   `-- writer_v2_test.dart (dart, 14 symbols)
|-- tools
|   `-- iphone_probe
|       `-- touch_native
|           |-- source
|           |   |-- book.dart (dart, 21 symbols)
|           |   |-- branches.dart (dart, 18 symbols)
|           |   |-- library.dart (dart, 5 symbols)
|           |   |-- main.dart (dart, 84 symbols)
|           |   `-- sprouting.dart (dart, 16 symbols)
|           `-- test
|               |-- carpet_reuse_test.dart (dart, 22 symbols)
|               |-- library_test.dart (dart, 39 symbols)
|               |-- probe_test.dart (dart, 54 symbols)
|               `-- window_test.dart (dart, 4 symbols)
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
