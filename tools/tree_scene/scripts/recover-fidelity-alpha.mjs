import { readFileSync, writeFileSync } from 'node:fs';
import { PNG } from 'pngjs';

try {
  const [blackPath, whitePath, outputPath, ...extra] = process.argv.slice(2);
  if (!blackPath || !whitePath || !outputPath || extra.length) {
    throw Error('用法：node recover-fidelity-alpha.mjs 黑底.png 白底.png 输出.png');
  }
  const black = PNG.sync.read(readFileSync(blackPath));
  const white = PNG.sync.read(readFileSync(whitePath));
  if (black.width !== white.width || black.height !== white.height) {
    throw Error('黑白底截图尺寸不一致');
  }
  const restored = new PNG({width: black.width, height: black.height});
  for (let i = 0; i < black.data.length; i += 4) {
    if (black.data[i + 3] !== 255 || white.data[i + 3] !== 255) {
      throw Error('请输入完全不透明的黑白底截图');
    }
    const transmission = [0, 1, 2].map(c => white.data[i + c] - black.data[i + c]);
    if (Math.min(...transmission) < -2 || Math.max(...transmission) - Math.min(...transmission) > 2) {
      throw Error(`黑白底合成不一致，像素编号 ${i / 4}`);
    }
    const alpha = 255 - Math.max(0, Math.round((transmission[0] + transmission[1] + transmission[2]) / 3));
    restored.data[i + 3] = alpha;
    // PNG 保存直通道颜色；黑底 RGB 是预乘值。
    for (let c = 0; c < 3; c++) {
      restored.data[i + c] = alpha ? Math.min(255, Math.round(255 * black.data[i + c] / alpha)) : 0;
    }
  }
  writeFileSync(outputPath, PNG.sync.write(restored));
} catch (error) {
  console.error(error.message);
  process.exitCode = 1;
}
