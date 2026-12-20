"""在独立构建目录内装配与手机书库相同的入口、字体和树图。"""
from pathlib import Path
from shutil import copy2, copytree

probe = Path("tools/iphone_probe/touch_native")
tree = Path("assets/source/magic_tree/approved_mobile")
copytree(probe / "source", "lib/probe", dirs_exist_ok=True)
copytree(tree / "branches", "assets/branches", dirs_exist_ok=True)
for name in ("six", "six-base", "soil", "sapling"):
    copy2(tree / f"{name}.png", "assets")
for name in ("chapter.ttf", "chapter-han.ttf", "OFL.txt"):
    copy2(probe.parent / "touch/fonts" / name, "assets")

spec = Path("pubspec.yaml")
text = spec.read_text(encoding="utf-8")
start = text.index("    - assets/tree_scene/")
end = text.index("    - assets/textures/", start)
text = text[:start] + '''    - assets/six.png
    - assets/six-base.png
    - assets/soil.png
    - assets/sapling.png
    - assets/branches/
    - assets/OFL.txt
''' + text[end:]
text = text.replace("    - shaders/fidelity_canopy.frag\n", "")
fonts = text.index("    - family: EasyCreateChapter")
text = text[:fonts] + '''    - family: ChapterSong
      fonts:
        - asset: assets/chapter.ttf
          weight: 600
    - family: ChapterSongHan
      fonts:
        - asset: assets/chapter-han.ttf
          weight: 600
''' + text[fonts:]
spec.write_text(text, encoding="utf-8")
tests = Path("test/ios_library")
tests.mkdir(parents=True, exist_ok=True)
for source in (probe / "test").glob("*_test.dart"):
    dart = source.read_text(encoding="utf-8")
    (tests / source.name).write_text(
        dart.replace("../source/", "package:novel_app/probe/"), encoding="utf-8"
    )
