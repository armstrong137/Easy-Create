{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  onEntrypointLoaded: async (engineInitializer) => {
    // Windows 版 WebKit 的合成层在窗口缩放后丢帧，iPhone 和 Mac 继续硬件绘制。
    const windowsWebKit = navigator.platform === 'Win32' && navigator.vendor.startsWith('Apple');
    const runner = await engineInitializer.initializeEngine({
      canvasKitForceCpuOnly: windowsWebKit,
    });
    const { repairCanvasKitPathFillType } = await import(
      new URL('canvaskit_path_compat.mjs', document.baseURI).href);
    // 按实际返回值探测，只回收旧实现的独立副本，不删除原路径或同源句柄。
    window.__easyCreatePathFillFix = repairCanvasKitPathFillType(window.flutterCanvasKit);
    await runner.runApp();
  },
});
