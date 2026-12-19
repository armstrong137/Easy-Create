import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import vm from 'node:vm';

const html = readFileSync(new URL('../../assets/planet_scene/index.html', import.meta.url), 'utf8');
const controls = html.slice(html.indexOf('let paused ='), html.indexOf('function applyViewState'));

test('隐藏启动不请求帧，恢复与暂停各生效一次', () => {
  let requests = 0;
  let cancels = 0;
  const scene = {
    params: new URLSearchParams('render=0'),
    window: {},
    animate() {},
    noteActivity() {},
    requestAnimationFrame: () => ++requests,
    cancelAnimationFrame: () => ++cancels,
  };
  vm.runInNewContext(controls + '\nrequestNextFrame();', scene);
  assert.equal(requests, 0);
  scene.window.resumeRender();
  scene.window.resumeRender();
  assert.equal(requests, 1);
  scene.window.pauseRender();
  assert.equal(cancels, 1);
});
