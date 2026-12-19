import 'package:flutter_test/flutter_test.dart';
import 'package:novel_app/presentation/outline/tree_scene/fidelity/fidelity_resources.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('页面已退出时立即取消高清资源加载', () async {
    var checks = 0;
    await expectLater(
      FidelityResources.load(
        keepLoading: () {
          checks++;
          return false;
        },
      ),
      throwsA(isA<StateError>()),
    );
    expect(checks, 1);
  });

  test('读取布局期间退出时在下一批图页前取消', () async {
    var active = true;
    final loading = FidelityResources.load(keepLoading: () => active);
    active = false;
    await expectLater(loading, throwsA(isA<StateError>()));
  });
}
