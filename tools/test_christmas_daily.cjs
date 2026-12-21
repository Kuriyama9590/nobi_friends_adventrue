'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const scriptPath = path.resolve(__dirname, '..', 'docs', '圣诞小屋', '日常进度.js');
const code = fs.readFileSync(scriptPath, 'utf8');

function loadFactory() {
  const sandbox = {};
  vm.createContext(sandbox);
  const before = new Set(Object.keys(sandbox));
  vm.runInContext(code, sandbox, { filename: scriptPath });
  const added = Object.keys(sandbox).filter((key) => !before.has(key));
  assert.deepEqual(added, ['createDailyProgress'], '脚本只应新增全局 createDailyProgress');
  assert.equal(typeof sandbox.createDailyProgress, 'function');
  return sandbox.createDailyProgress;
}

function snapshot(value) {
  assert.equal(Array.isArray(value), true, 'finished() 应返回数组');
  return Array.from(value);
}

let passed = 0;
function test(name, fn) {
  fn();
  passed += 1;
  console.log('通过 ' + name);
}

test('全局导出与实例隔离', () => {
  const createDailyProgress = loadFactory();
  const p1 = createDailyProgress({ a: ['一'] });
  const p2 = createDailyProgress({ a: ['一'] });
  ['step', 'next', 'act', 'reset', 'undo', 'finished', 'count'].forEach((key) => {
    assert.equal(typeof p1[key], 'function');
  });
  assert.equal(p1.act('a'), 1);
  assert.equal(p1.step('a'), 1);
  assert.equal(p1.count('a'), 1);
  assert.equal(p2.step('a'), 0);
  assert.equal(p2.count('a'), 0);
  assert.deepEqual(snapshot(p2.finished()), []);
});

test('多活动推进、完成态与重玩', () => {
  const createDailyProgress = loadFactory();
  const recipes = {
    cook: ['洗菜', '切菜', '下锅'],
    tidy: ['收桌子', '擦桌子'],
    wash: ['浸泡', '搓洗', '漂洗', '晾晒']
  };
  const p = createDailyProgress(recipes);

  Object.keys(recipes).forEach((id) => {
    assert.equal(p.step(id), 0);
    assert.equal(p.next(id), recipes[id][0]);
    assert.equal(p.count(id), 0);
    assert.equal(p.undo(id), 0);
  });
  assert.deepEqual(snapshot(p.finished()), []);

  assert.equal(p.act('cook'), 1);
  assert.equal(p.next('cook'), '切菜');
  assert.equal(p.act('cook'), 2);
  assert.equal(p.next('cook'), '下锅');
  assert.equal(p.act('cook'), 3);
  assert.equal(p.next('cook'), '再来一次');
  assert.equal(p.count('cook'), 1);
  assert.deepEqual(snapshot(p.finished()), ['cook']);
  assert.equal(p.step('tidy'), 0);
  assert.equal(p.step('wash'), 0);
  assert.equal(p.count('tidy'), 0);
  assert.equal(p.count('wash'), 0);

  assert.equal(p.act('cook'), 0);
  assert.equal(p.step('cook'), 0);
  assert.equal(p.next('cook'), '洗菜');
  assert.equal(p.count('cook'), 1);
  assert.deepEqual(snapshot(p.finished()), ['cook']);

  assert.equal(p.act('tidy'), 1);
  assert.equal(p.act('tidy'), 2);
  assert.equal(p.next('tidy'), '再来一次');
  assert.equal(p.count('tidy'), 1);
  assert.deepEqual(snapshot(p.finished()), ['cook', 'tidy']);

  for (let i = 1; i <= 4; i += 1) {
    assert.equal(p.act('wash'), i);
  }
  assert.equal(p.next('wash'), '再来一次');
  assert.equal(p.count('wash'), 1);
  assert.deepEqual(snapshot(p.finished()), ['cook', 'tidy', 'wash']);
});

test('reset 只影响指定活动，重置后可重新计数', () => {
  const createDailyProgress = loadFactory();
  const p = createDailyProgress({ cook: ['洗菜', '切菜', '下锅'], tidy: ['收桌子', '擦桌子'], wash: ['浸泡', '漂洗'] });

  p.act('cook');
  p.act('cook');
  p.act('cook');
  p.act('tidy');
  p.act('wash');
  p.act('wash');
  assert.deepEqual(snapshot(p.finished()), ['cook', 'wash']);
  assert.equal(p.count('cook'), 1);
  assert.equal(p.count('tidy'), 0);
  assert.equal(p.count('wash'), 1);

  assert.equal(p.reset('tidy'), 0);
  assert.equal(p.step('tidy'), 0);
  assert.equal(p.next('tidy'), '收桌子');
  assert.equal(p.step('cook'), 3);
  assert.equal(p.step('wash'), 2);
  assert.equal(p.count('tidy'), 0);

  assert.equal(p.act('tidy'), 1);
  assert.equal(p.reset('tidy'), 0);
  assert.equal(p.step('tidy'), 0);
  assert.equal(p.count('cook'), 1);
  assert.equal(p.count('wash'), 1);
  assert.deepEqual(snapshot(p.finished()), ['cook', 'wash']);

  assert.equal(p.reset('wash'), 0);
  assert.equal(p.step('wash'), 0);
  assert.equal(p.count('wash'), 1);
  assert.deepEqual(snapshot(p.finished()), ['cook', 'wash']);
  assert.equal(p.act('wash'), 1);
  assert.equal(p.act('wash'), 2);
  assert.equal(p.count('wash'), 2);
  assert.equal(p.step('cook'), 3);
  assert.deepEqual(snapshot(p.finished()), ['cook', 'wash']);
});

test('撤销回退、记录保留且不能刷次数', () => {
  const createDailyProgress = loadFactory();
  const p = createDailyProgress({ make: ['a', 'b', 'c', 'd'] });

  assert.equal(p.step('make'), 0);
  assert.equal(p.undo('make'), 0);
  assert.equal(p.act('make'), 1);
  assert.equal(p.undo('make'), 0);
  assert.equal(p.undo('make'), 0);
  assert.equal(p.step('make'), 0);
  assert.equal(p.count('make'), 0);
  assert.deepEqual(snapshot(p.finished()), []);

  assert.equal(p.act('make'), 1);
  assert.equal(p.act('make'), 2);
  assert.equal(p.act('make'), 3);
  assert.equal(p.act('make'), 4);
  assert.equal(p.next('make'), '再来一次');
  assert.equal(p.count('make'), 1);
  assert.deepEqual(snapshot(p.finished()), ['make']);

  assert.equal(p.undo('make'), 3);
  assert.equal(p.next('make'), 'd');
  assert.equal(p.count('make'), 1);
  assert.deepEqual(snapshot(p.finished()), ['make']);

  assert.equal(p.act('make'), 4);
  assert.equal(p.count('make'), 1);
  assert.equal(p.next('make'), '再来一次');
  assert.deepEqual(snapshot(p.finished()), ['make']);

  assert.equal(p.undo('make'), 3);
  assert.equal(p.undo('make'), 2);
  assert.equal(p.act('make'), 3);
  assert.equal(p.act('make'), 4);
  assert.equal(p.count('make'), 1);
  assert.deepEqual(snapshot(p.finished()), ['make']);

  assert.equal(p.act('make'), 0);
  assert.equal(p.step('make'), 0);
  assert.equal(p.next('make'), 'a');
  assert.equal(p.count('make'), 1);
  assert.deepEqual(snapshot(p.finished()), ['make']);

  for (let i = 1; i <= 4; i += 1) {
    assert.equal(p.act('make'), i);
  }
  assert.equal(p.count('make'), 2);
  assert.deepEqual(snapshot(p.finished()), ['make']);

  assert.equal(p.undo('make'), 3);
  assert.equal(p.act('make'), 4);
  assert.equal(p.count('make'), 2);

  assert.equal(p.reset('make'), 0);
  for (let i = 1; i <= 4; i += 1) {
    assert.equal(p.act('make'), i);
  }
  assert.equal(p.count('make'), 3);
  assert.deepEqual(snapshot(p.finished()), ['make']);
});

test('finished 返回快照且重玩后保留、不重复', () => {
  const createDailyProgress = loadFactory();
  const p = createDailyProgress({ a: ['x'], b: ['y', 'z'] });

  const first = p.finished();
  assert.deepEqual(snapshot(first), []);
  first.push('leak');
  assert.deepEqual(snapshot(p.finished()), []);

  assert.equal(p.act('a'), 1);
  assert.deepEqual(snapshot(p.finished()), ['a']);
  const snap = p.finished();
  snap.push('b');
  snap[0] = 'changed';
  assert.deepEqual(snapshot(p.finished()), ['a']);
  assert.notEqual(p.finished(), p.finished());

  assert.equal(p.act('b'), 1);
  assert.equal(p.act('b'), 2);
  assert.deepEqual(snapshot(p.finished()), ['a', 'b']);

  p.undo('b');
  p.undo('b');
  p.reset('b');
  p.act('a');
  assert.equal(p.step('a'), 0);
  assert.deepEqual(snapshot(p.finished()), ['a', 'b']);

  assert.equal(p.act('a'), 1);
  assert.deepEqual(snapshot(p.finished()), ['a', 'b']);
  assert.equal(p.count('a'), 2);
  assert.equal(p.count('b'), 1);

  const fresh = createDailyProgress({ a: ['x'], b: ['y', 'z'] });
  assert.deepEqual(snapshot(fresh.finished()), []);
});

test('边界：单动作、空动作、未知活动与配方拷贝', () => {
  const createDailyProgress = loadFactory();
  const recipe = { one: ['唯一'], empty: [], odd: 'not-array' };
  const p = createDailyProgress(recipe);
  recipe.one.push('后来追加');

  assert.equal(p.step('one'), 0);
  assert.equal(p.next('one'), '唯一');
  assert.equal(p.act('one'), 1);
  assert.equal(p.next('one'), '再来一次');
  assert.equal(p.count('one'), 1);
  assert.equal(p.undo('one'), 0);
  assert.equal(p.next('one'), '唯一');
  assert.equal(p.count('one'), 1);
  assert.equal(p.act('one'), 1);
  assert.equal(p.count('one'), 1);
  assert.equal(p.reset('one'), 0);
  assert.equal(p.act('one'), 1);
  assert.equal(p.next('one'), '再来一次');
  assert.equal(p.count('one'), 2);

  ['empty', 'odd'].forEach((id) => {
    assert.equal(p.step(id), 0);
    assert.equal(p.next(id), '再来一次');
    assert.equal(p.act(id), 0);
    assert.equal(p.undo(id), 0);
    assert.equal(p.reset(id), 0);
    assert.equal(p.count(id), 0);
    assert.deepEqual(snapshot(p.finished()), ['one']);
  });

  assert.equal(p.step('missing'), 0);
  assert.equal(p.next('missing'), '');
  assert.equal(p.act('missing'), 0);
  assert.equal(p.undo('missing'), 0);
  assert.equal(p.reset('missing'), 0);
  assert.equal(p.count('missing'), 0);
  assert.deepEqual(snapshot(p.finished()), ['one']);

  const bare = createDailyProgress();
  assert.equal(bare.step('x'), 0);
  assert.equal(bare.next('x'), '');
  assert.equal(bare.act('x'), 0);
  assert.equal(bare.reset('x'), 0);
  assert.equal(bare.undo('x'), 0);
  assert.equal(bare.count('x'), 0);
  assert.deepEqual(snapshot(bare.finished()), []);
});

console.log('全部通过：' + passed + ' 项');
