// node --test tools/test_winter_web.cjs
// 加载出包时实际注入的脚本。仅用内存假页和可控异步回执，不接触浏览器、存档或网络。
const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const code = fs.readFileSync(path.join(__dirname, "winter_web_head.html"), "utf8")
  .split("<script>")[1].split("</script>")[0];
const tick = () => new Promise(resolve => setImmediate(resolve));
function deferred() {
  let resolve;
  const promise = new Promise(done => { resolve = done; });
  return {promise, resolve};
}

function page(locks = {held:false}) {
  const events = new Map(), nodes = new Map(), timers = new Map();
  const state = {errors:[], reloads:0};
  let id = 0;
  const win = {
    isSecureContext:true, indexedDB:{},
    addEventListener(name, cb) { events.set(name, cb); },
    removeEventListener(name, cb) { if (events.get(name) === cb) events.delete(name); }
  };
  const document = {
    body:{appendChild(el) { nodes.set(el.id, el); }},
    addEventListener: win.addEventListener,
    createElement() { return {children:[], setAttribute(){},
      append(...items){this.children.push(...items);}, showModal(){this.open=true;},
      remove(){nodes.delete(this.id);}}; },
    getElementById(key) { return nodes.get(key); }
  };
  const navigator = {locks:{
    async request(name, options, cb) {
      assert.equal(name, "winter-save");
      assert.equal(options.ifAvailable, true);
      if (locks.held) return cb(null);
      locks.held = true;
      try { return await cb({name}); } finally { locks.held = false; }
    }
  }};
  const location = {protocol:"https:", reload() { state.reloads++; }};
  vm.runInNewContext(code, {window:win, navigator, document, location,
    setTimeout(cb, ms) { timers.set(++id, {cb, ms}); return id; },
    clearTimeout(key) { timers.delete(key); }});
  const api = win.WinterWeb;
  const storage = {_idbfs:true, _syncing:false, sync:async()=>null}, os = {};
  return {api, os, state, storage, events, timers, locks, document, win,
    start: fn => api.start(fn, err => state.errors.push(String(err))),
    mount: fn => { storage.sync = fn; api.mount(storage, os); },
    note: () => nodes.get("winter-save")?.textContent || "",
    show: () => events.get("pageshow")({persisted:true})};
}

test("完整读取资源包，遇到截断、超长、停滞、非 200 或断流均拒绝启动", async () => {
  for (const reason of ["ok","short","long","error","abort","idle","code","throw"]) {
    const p = page(), progress = {loaded:0, done:false};
    p.win.XMLHttpRequest=class {
      open(method,url,async) { assert.deepEqual([method,url,async],["GET","index.pck",true]); }
      abort() { this.onabort(); }
      send() {
        assert.equal(this.responseType,"arraybuffer");
        this.onprogress({loaded:2});
        assert.equal(progress.loaded,2);
        if(reason==="throw") throw Error("closed");
        if(reason==="error") return this.onerror();
        if(reason==="abort") return this.abort();
        if(reason==="idle") return;
        this.status=reason==="code" ? 404 : 200;
        this.response=reason==="short" ? new ArrayBuffer(2) :
          reason==="long" ? new ArrayBuffer(6) : Uint8Array.of(7,9,0,3).buffer;
        this.onload();
      }
    };
    const result = p.api.readPack("index.pck",progress,4);
    if(reason==="idle") [...p.timers.values()].find(t=>t.ms===90000).cb();
    if (reason === "ok") {
      assert.deepEqual([...new Uint8Array(await result)],[7,9,0,3]);
      assert.deepEqual(progress,{loaded:4,done:true});
    } else {
      await assert.rejects(result,/没有下载完整/);
      assert.equal(progress.done,false);
    }
    assert.equal(p.timers.size,0);
  }
});

test("退出前保存失败可按家庭下载、取消或重试，写入成功后再退出", async () => {
  const p=page(), choices=[];
  let fail=true;
  p.mount(async()=>fail ? new Error("quota") : null);
  assert.equal(p.api.needsSave(),false);
  p.api.save(true);
  await p.os._fs_sync_promise;
  assert.equal(p.api.needsSave(),true);
  p.api.guardExit(a=>choices.push(a));
  const panel=()=>p.document.getElementById("winter-quit");
  const key=title=>panel().children.find(el=>el.textContent===title);
  assert.ok(panel().open);
  assert.equal(p.state.reloads,0);
  key("下载日常小家").onclick();
  p.api.backupNotice(true);
  assert.match(panel().children[0].textContent,/下载列表/);
  key("下载圣诞故事").onclick();
  p.api.backupNotice(false);
  assert.match(panel().children[0].textContent,/没有可导出/);
  key("返回游戏").onclick();
  assert.equal(panel(),undefined);
  assert.deepEqual(choices,["daily","story","cancel"]);
  p.api.guardExit(a=>choices.push(a));
  key("重试保存").onclick();
  await p.os._fs_sync_promise;
  assert.ok(!key("重试保存").disabled);
  fail=false;
  key("重试保存").onclick();
  await p.os._fs_sync_promise;
  assert.equal(p.api.needsSave(),false);
  assert.match(panel().children[0].textContent,/安全退出/);
  assert.equal(p.events.has("beforeunload"),false);
  key("退出游戏").onclick();
  assert.equal(choices.at(-1),"exit");
  assert.equal(panel(),undefined);
});

test("退出时写入挂起，超时后还能返回，放弃需要第二次明确选择", async () => {
  const p=page(), stuck=deferred(), choices=[];
  p.mount(()=>stuck.promise);
  p.api.save(true);
  p.api.guardExit(a=>choices.push(a));
  const panel=()=>p.document.getElementById("winter-quit");
  const key=title=>panel().children.find(el=>el.textContent===title);
  const retry=key("重试保存");
  retry.onclick();
  assert.ok(retry.disabled);
  [...p.timers.values()].find(t=>t.ms===30000).cb();
  assert.equal(retry.disabled,false);
  panel().oncancel({preventDefault(){}});
  assert.deepEqual(choices,["cancel"]);
  p.api.guardExit(a=>choices.push(a));
  key("放弃保存…").onclick();
  const confirm=key("确定丢弃未保存进度并退出");
  assert.ok(confirm.disabled);
  assert.deepEqual(choices,["cancel"]);
  [...p.timers.values()].find(t=>t.ms===500).cb();
  assert.equal(confirm.disabled,false);
  confirm.onclick();
  assert.deepEqual(choices,["cancel","exit"]);
  stuck.resolve(null);
  await p.os._fs_sync_promise;
  assert.equal(panel(),undefined);
});

test("两笔保存串行，以较新的实际回执解除离页提示", async () => {
  const p = page(), a = deferred(), b = deferred();
  let calls = 0;
  p.mount(() => (++calls === 1 ? a : b).promise);
  p.api.save(true);
  p.api.save(false);
  await tick();
  assert.equal(calls, 1);
  a.resolve(null);
  await tick();
  assert.equal(calls, 2);
  assert.match(p.note(), /正在保存/);
  assert.ok(p.events.has("beforeunload"));
  b.resolve(null);
  await p.os._fs_sync_promise;
  assert.match(p.note(), /已保存在这个浏览器/);
  assert.equal(p.events.has("beforeunload"), false);
});

test("恢复进度等待浏览器真正写入，失败与重试分别通知游戏", async () => {
  const p=page(), writing=deferred(), result=[];
  let attempt=0;
  p.mount(()=>++attempt===1 ? writing.promise : Promise.resolve(null));
  const first=p.api.confirmSave(ok=>result.push(ok));
  await tick();
  assert.deepEqual(result,[]);
  writing.resolve(new Error("quota"));
  await first;
  assert.deepEqual(result,[false]);
  await p.api.confirmSave(ok=>result.push(ok));
  assert.deepEqual(result,[false,true]);
  assert.equal(p.events.has("beforeunload"),false);
});

test("恢复写入超时后仍能下载或重试，旧请求不会确认新进度", async () => {
  const p=page(), a=deferred(), b=deferred(), calls=[];
  let attempt=0;
  p.mount(()=>++attempt===1 ? a.promise : b.promise);
  p.api.confirmSave(ok=>calls.push(["old",ok]));
  await tick();
  const timer=[...p.timers.values()].find(t=>t.ms===30000);
  timer.cb();
  assert.deepEqual(calls,[["old",false]]);
  assert.ok(p.events.has("beforeunload"));
  const job=p.api.confirmSave(ok=>calls.push(["new",ok]));
  a.resolve(null);
  await tick();
  assert.deepEqual(calls,[["old",false]]);
  assert.equal(attempt,2);
  b.resolve(null);
  await job;
  assert.deepEqual(calls,[["old",false],["new",true]]);
  assert.equal(p.events.has("beforeunload"),false);
});

test("后台补写恢复成功只通知一次，已退出的事务不再回调", async () => {
  for (const cancel of [false,true]) {
    const p=page(), calls=[];
    let count=0;
    p.mount(async()=>++count===1 ? new Error("quota") : null);
    await p.api.confirmSave(ok=>calls.push(ok));
    if(cancel) p.api.cancelConfirmation();
    p.events.get("blur")();
    await p.os._fs_sync_promise;
    p.api.save(false);
    await p.os._fs_sync_promise;
    assert.deepEqual(calls,cancel ? [false] : [false,true]);
    assert.equal(p.events.has("beforeunload"),false);
  }
});

test("网页导入区分取消、空文件、超长和读取失败，旧文件迟到时忽略", async () => {
  const p=page(), calls=[], reading=deferred();
  let input;
  p.document.createElement=()=>input={remove(){}, click(){}};
  function pick(file) {
    p.api.pickSave((bytes,reason)=>calls.push([bytes?.byteLength || 0,reason]));
    input.files=file ? [file] : [];
    return input.onchange();
  }
  await pick(null);
  await pick({size:0});
  await pick({size:2097153});
  await pick({size:4,arrayBuffer:async()=>new ArrayBuffer(3)});
  await pick({size:4,arrayBuffer:async()=>{throw new Error("read");}});
  const old=pick({size:4,arrayBuffer:()=>reading.promise});
  p.api.cancelPicker();
  await pick({size:5,arrayBuffer:async()=>new ArrayBuffer(5)});
  reading.resolve(new ArrayBuffer(4));
  await old;
  assert.deepEqual(calls,[[0,"cancel"],[0,"empty"],[0,"large"],[0,"error"],[0,"error"],[5,"ok"]]);
});

test("拒绝忙碌、没有挂载或异常的同步，空间恢复后可重试", async () => {
  for (const reason of ["busy","unmounted","throw","reject","callback"]) {
    const p = page();
    let calls = 0, fail = true;
    p.mount(function () {
      calls++;
      if (!fail) return Promise.resolve(null);
      if (reason === "callback") return Promise.resolve(new Error("quota"));
      this._syncing = true;
      if (reason === "throw") throw new Error("quota");
      return Promise.reject();
    });
    p.storage._syncing = reason === "busy";
    p.storage._idbfs = reason !== "unmounted";
    p.api.save(true);
    await p.os._fs_sync_promise;
    assert.match(p.note(), /没有保存成功/, reason);
    assert.ok(p.events.has("beforeunload"));
    assert.equal(calls, ["busy","unmounted"].includes(reason) ? 0 : 1);
    assert.equal(p.storage._syncing, reason === "busy");
    fail = p.storage._syncing = false;
    p.storage._idbfs = true;
    p.api.save(true);
    await p.os._fs_sync_promise;
    assert.match(p.note(), /已保存在这个浏览器/);
  }
});

test("从页面缓存恢复时等持久化完成，写入失败保留当前页面", async () => {
  for (const fail of [false, true]) {
    const p = page(), saved = deferred();
    p.api.enter();
    p.mount(() => saved.promise);
    p.api.bindGame(() => p.api.save(false), null);
    p.events.get("pagehide")();
    const restore = p.show();
    await tick();
    assert.equal(p.state.reloads, 0);
    saved.resolve(fail ? new Error("quota") : null);
    await restore;
    assert.equal(p.state.reloads, fail ? 0 : 1);
    assert.equal(p.events.has("beforeunload"), fail);
  }
});

test("初始化读取失败和超时后均不启动，迟到的读回执不能重入", async () => {
  for (const reason of ["read","reject","timeout"]) {
    const p = page(), read = deferred();
    let started = false;
    const job = p.start(async () => {
      await p.api.readFS(reason === "read" ? new Error("read") :
        reason === "reject" ? Promise.reject(new Error("mount")) : read.promise);
      started = true;
    });
    if (reason === "timeout") {
      const timer = [...p.timers.values()].find(t => t.ms === 30000);
      timer.cb();
    }
    await job;
    read.resolve(null);
    await tick();
    assert.equal(started, false);
    assert.equal(p.locks.held, false);
    assert.equal(p.state.errors.length, 1);
    assert.equal(p.timers.size, 0);
  }
});

test("进入游戏前抛错会放锁，主循环开始后必须等退出", async () => {
  const p = page();
  await p.start(() => { throw new Error("load"); });
  assert.equal(p.locks.held, false);
  const first = page(), other = page(first.locks);
  const job = first.start(async () => {
    first.api.enter();
    throw new Error("late");
  });
  await tick();
  assert.match(first.state.errors[0], /late/);
  assert.equal(first.locks.held, true);
  let entered = false;
  await other.start(() => { entered = true; });
  assert.match(other.state.errors[0], /另一页/);
  assert.equal(entered, false);
  first.api.exit(1);
  await job;
  assert.equal(first.locks.held, false);
});
