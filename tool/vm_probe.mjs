// 通过 Dart VM Service 确认应用真的渲染出了界面，而不是只看进程活着。
const wsUrl = process.argv[2];
const ws = new WebSocket(wsUrl);
let id = 0;
const pending = new Map();
function rpc(method, params) {
  return new Promise((resolve, reject) => {
    const mid = String(++id);
    pending.set(mid, { resolve, reject });
    ws.send(JSON.stringify({ jsonrpc: '2.0', id: mid, method, params }));
  });
}
ws.addEventListener('message', (ev) => {
  const msg = JSON.parse(ev.data);
  if (msg.id && pending.has(msg.id)) {
    const { resolve, reject } = pending.get(msg.id);
    pending.delete(msg.id);
    msg.error ? reject(new Error(JSON.stringify(msg.error))) : resolve(msg.result);
  }
});
ws.addEventListener('open', async () => {
  await rpc('getVersion', {});
  const vm = await rpc('getVM', {});
  const isolates = await rpc('listIsolates', {}).catch(() => null);
  const iso = (isolates?.isolates ?? vm.isolates ?? [])[0] ?? null;
  if (!iso) throw new Error('no isolate');
  const isoId = iso.id ?? `isolates/${iso.number}`;
  const methods = await rpc('getMethodList', { isolateId: isoId }).catch((e) => ({ error: String(e) }));
  const names = methods.methods ?? [];
  console.log('METHODS', names.length, names.filter((n) => /debug|ext\./.test(n)).slice(0, 12).join(','));
  const dump = await rpc('ext.flutter.debugDumpApp', { isolateId: isoId });
  await rpc('ext.flutter.debugDumpRenderTree', { isolateId: isoId }).catch(() => null);
  const text = dump.renderTree ?? JSON.stringify(dump);
  const lines = String(text).split('\n');
  console.log('ISOLATE', iso.id ?? iso.number);
  console.log('LINES', lines.length, 'CHARS', String(text).length);
  const hits = ['StreamTvApp', 'RootPage', 'NavigationBar', 'NavigationRail', '添加源', '频道', '节目单', 'SourcesPage', 'GuidePage', 'Text(', 'Icon'];
  for (const h of hits) if (String(text).includes(h)) console.log('HAS', h);
  const interesting = lines.filter((l) => /添加源|频道|节目单|来源|搜索|收藏|RootPage|SourcesPage|GuidePage|HomePage/.test(l));
  console.log(interesting.slice(0, 25).join('\n'));
  ws.close();
  process.exit(0);
});
ws.addEventListener('error', (e) => {
  console.error('WS_ERROR', e.message ?? e.type);
  process.exit(1);
});
setTimeout(() => { console.error('TIMEOUT'); process.exit(1); }, 30000);
