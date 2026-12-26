import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import '../../core/content_font.dart';
import 'reel.dart';

const _prints = ['tide', 'pine', 'dawn'];
String printAsset(int scene) =>
    'assets/textures/jacket-${_prints[scene % 3]}.jpg';

/// 书衣始终按原版比例完整排印，书名和书背随实际书稿生成。
class Jacket extends StatelessWidget {
  const Jacket({
    super.key,
    required this.title,
    required this.scene,
    this.small = false,
  });
  final int scene;
  final String title;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final ink = scene == 0 ? const Color(0xff102c50) : const Color(0xfffff5d7);
    final latin = contentUsesBrandFont(title);
    final story = openings[scene];
    final name =
        title == story.title || title == story.title.replaceAll(' ', '')
        ? story.name
        : null;
    final heading = title == story.title ? title.replaceAll(' ', '') : title;
    return RepaintBoundary(
      child: AspectRatio(
        aspectRatio: .672,
        child: LayoutBuilder(
          builder: (context, b) {
            final w = b.maxWidth;
            final radius = BorderRadius.horizontal(
              left: Radius.circular(w * .014),
              right: Radius.circular(w * .033),
            );
            return DecoratedBox(
              decoration: BoxDecoration(
                color: const [
                  Color(0xfff3ebda),
                  Color(0xff11514d),
                  Color(0xffac3425),
                ][scene],
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    blurRadius: w * .14,
                    offset: Offset(w * .016, w * .095),
                    spreadRadius: -w * .034,
                    color: const Color(0x45121824),
                  ),
                  BoxShadow(
                    blurRadius: w * .028,
                    offset: Offset(w * .003, w * .018),
                    color: const Color(0x32080f18),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.asset(
                      printAsset(scene),
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                      cacheWidth: kIsWeb
                          ? null
                          : small
                          ? 192
                          : 840,
                    ),
                    Positioned(
                      left: w * .078,
                      top: w * .135,
                      right: w * .052,
                      child: MediaQuery.withNoTextScaling(
                        child: Column(
                          children: [
                            SizedBox(
                              height: w * .15,
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  heading.characters.take(14).join() +
                                      (heading.characters.length > 14
                                          ? '…'
                                          : ''),
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: w * (latin ? 0.146 : .137),
                                    height: 1.04,
                                    color: ink,
                                    fontWeight: FontWeight.w600,
                                    fontFamily: latin
                                        ? 'EasyCreateBrand'
                                        : appFontFamily,
                                    fontFamilyFallback: brandFallback,
                                    letterSpacing: w * (latin ? 0.002 : .021),
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(height: w * .024),
                            if (name != null)
                              Text(
                                name,
                                style: TextStyle(
                                  fontFamily: 'EasyCreateBrand',
                                  fontSize: w * .063,
                                  height: 1.14,
                                  fontStyle: FontStyle.italic,
                                  color: ink,
                                ),
                              )
                            else
                              SizedBox(
                                height: w * .054,
                                child: Center(
                                  child: Container(
                                    height: w * .003,
                                    width: w * .12,
                                    color: ink,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    // 书脊压槽、封面高光和侧边的页口用独立明度层描出。
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Color(0x99000000),
                            Color(0x28ffffff),
                            Color(0x13ffffff),
                            Color(0x19000000),
                            Color(0x43000000),
                            Color(0x18ffffff),
                            Color(0x00ffffff),
                            Color(0x00ffffff),
                            Color(0x1c000000),
                          ],
                          stops: [0, .01, .024, .041, .049, .059, .085, .99, 1],
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: radius,
                        border: Border.all(
                          width: .5,
                          color: const Color(0x30101012),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        height: w * .013,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x00000000), Color(0x48101018)],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
