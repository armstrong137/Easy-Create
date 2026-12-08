import { execFileSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { PNG } from 'pngjs';

const [adbPath, serial, apkPath, shot, output] = process.argv.slice(2);
if (!adbPath || !serial || !apkPath || !output || !/^[a-z0-9]+(?:-[a-z0-9]+)*$/.test(shot ?? '')) {
  throw Error('用法：node capture-fidelity-android-shot.mjs <adb> <设备ID> <G1 APK> <镜头名> <证据目录>');
}
const apkPackage = 'com.easycreate.fidelity_g1candidate';
const digest = data => createHash('sha256').update(data).digest('hex');
function adb(...args) {
  try {
    return execFileSync(adbPath, ['-s', serial, ...args], {
      maxBuffer: 96 * 1024 * 1024, timeout: 45000, windowsHide: true,
    });
  } catch (error) {
    throw Error('ADB ' + args[0] + ' 失败：' + (error.stderr?.toString().trim() || error.message));
  }
}
const shell = (...args) => adb('shell', ...args).toString('utf8').trim();
const property = name => shell('getprop', name);

if (adb('get-state').toString('utf8').trim() !== 'device') throw Error('Android 设备未联机');
if (property('ro.kernel.qemu') === '1' || property('ro.boot.qemu') === '1') {
  throw Error('模拟器不能用于实体截图验收');
}
const installed = shell('pm', 'path', apkPackage).split(/\r?\n/);
if (installed.length !== 1 || !/^package:\/[A-Za-z0-9/._=+~\-]+\/base\.apk$/.test(installed[0])) {
  throw Error('未找到可核对的单一 G1 安装包');
}
const apkSha256 = digest(readFileSync(apkPath));
if (digest(adb('exec-out', 'cat', installed[0].slice('package:'.length))) !== apkSha256) {
  throw Error('设备上的 G1 APK 与指定文件哈希不同');
}

function checkForeground() {
  const resumed = shell('dumpsys', 'activity', 'activities').split(/\r?\n/).find(line =>
    /(?:topResumedActivity|mResumedActivity)/.test(line) && line.includes(apkPackage + '/'));
  if (!resumed) throw Error('当前前台未确认是 G1 复验应用');
}
checkForeground();
const png = adb('exec-out', 'screencap', '-p');
const image = PNG.sync.read(png);
checkForeground();

const record = {
  capturedAtUtc: new Date().toISOString(),
  platform: 'android',
  model: property('ro.product.model'),
  androidVersion: property('ro.build.version.release'),
  apiLevel: property('ro.build.version.sdk'),
  displaySize: shell('wm', 'size'),
  displayDensity: shell('wm', 'density'),
  packageName: apkPackage,
  apkSha256,
  shot,
  physicalSize: [image.width, image.height],
  png: shot + '.png',
  pngSha256: digest(png),
};
const directory = resolve(output);
mkdirSync(directory, { recursive: true });
writeFileSync(resolve(directory, shot + '.png'), png, { flag: 'wx' });
writeFileSync(resolve(directory, shot + '.json'), JSON.stringify(record, null, 2) + '\n', { flag: 'wx' });
console.log(record);
