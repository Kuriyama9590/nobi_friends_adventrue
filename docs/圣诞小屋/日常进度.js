// 圣诞小屋日常进度：纯内存逻辑，由页面脚本调用 createDailyProgress(recipes) 创建实例。
function createDailyProgress(recipes) {
  'use strict';

  var source = recipes && typeof recipes === 'object' ? recipes : {};
  var state = Object.create(null);
  var finishedIds = [];

  Object.keys(source).forEach(function (id) {
    var list = source[id];
    state[id] = {
      actions: Array.isArray(list) ? list.slice() : [],
      step: 0,
      count: 0,
      credited: false,
      finished: false
    };
  });

  function find(id) {
    return Object.prototype.hasOwnProperty.call(state, id) ? state[id] : null;
  }

  function step(id) {
    var s = find(id);
    return s ? s.step : 0;
  }

  function next(id) {
    var s = find(id);
    if (!s) return '';
    if (s.step >= s.actions.length) return '再来一次';
    return s.actions[s.step];
  }

  function act(id) {
    var s = find(id);
    if (!s) return 0;
    var total = s.actions.length;
    if (s.step >= total) {
      s.step = 0;
      s.credited = false;
      return 0;
    }
    s.step += 1;
    if (s.step === total) {
      if (!s.credited) {
        s.credited = true;
        s.count += 1;
      }
      if (!s.finished) {
        s.finished = true;
        finishedIds.push(id);
      }
    }
    return s.step;
  }

  function reset(id) {
    var s = find(id);
    if (!s) return 0;
    s.step = 0;
    s.credited = false;
    return 0;
  }

  function undo(id) {
    var s = find(id);
    if (!s || s.step <= 0) return 0;
    s.step -= 1;
    return s.step;
  }

  function finished() {
    return finishedIds.slice();
  }

  function count(id) {
    var s = find(id);
    return s ? s.count : 0;
  }

  return {
    step: step,
    next: next,
    act: act,
    reset: reset,
    undo: undo,
    finished: finished,
    count: count
  };
}
