// arena-bake.js — EVO-09 전투 아레나를 씬에 굽는 도구 (Node)
// ----------------------------------------------------------------------------
// 아레나(jrpg_evo_arena.lua)는 씬의 빈 액터 "BattleArenaAnchor"에 컴포넌트로 붙는다.
//   1) anchor <scene>  : 씬에 빈 BattleArenaAnchor가 없으면 넣는다 (기본 위치 -0.5, -35.8, 0)
//   2) 그 씬으로 PIE를 한 번 실행 → 앵커가 비어 있으므로 Lua가 아레나를 만들고
//      HitoriProject/Saved/EvoArenaBake.json 으로 앵커 액터를 그대로 저장한다
//   3) merge <scene>   : 저장된 앵커로 씬의 BattleArenaAnchor를 바꾼다 → 다음부터 씬 로드만으로 아레나가 있다
//   reset <scene>      : 앵커를 다시 비운다 (아레나 배치 Lua를 고친 뒤 다시 구울 때. 위치는 유지)
//
// 사용: node Tools/Evo/arena-bake.js <anchor|merge|reset> HitoriProject/Content/Scenes/<씬>.scene
// ----------------------------------------------------------------------------
const fs = require('fs');
const path = require('path');

const ANCHOR = 'BattleArenaAnchor';
const BAKE = path.join(__dirname, '..', '..', 'HitoriProject', 'Saved', 'EvoArenaBake.json');
const DEFAULT_LOC = { X: -0.5, Y: -35.8, Z: 0.0 };

const [cmd, sceneArg] = process.argv.slice(2);
if (!cmd || !sceneArg) {
  console.error('usage: node Tools/Evo/arena-bake.js <anchor|merge|reset> <scene file>');
  process.exit(2);
}
let text = fs.readFileSync(sceneArg, 'utf8');
JSON.parse(text);   // 처음부터 깨진 파일이면 손대지 않는다

// 문자열을 인식하며 '{' / '[' 의 짝을 찾는다
function matchForward(s, open) {
  let depth = 0, inStr = false;
  for (let i = open; i < s.length; i++) {
    const c = s[i];
    if (inStr) { if (c === '\\') i++; else if (c === '"') inStr = false; continue; }
    if (c === '"') inStr = true;
    else if (c === '{' || c === '[') depth++;
    else if (c === '}' || c === ']') { depth--; if (depth === 0) return i; }
  }
  return -1;
}

// Actors 배열의 [여는 위치, 닫는 위치]와 직계 원소 범위들
function actorElems(s) {
  const key = s.indexOf('"Actors"');
  const open = s.indexOf('[', key);
  const close = matchForward(s, open);
  const elems = [];
  let i = open + 1;
  while (i < close) {
    const o = s.indexOf('{', i);
    if (o < 0 || o > close) break;
    const c = matchForward(s, o);
    elems.push([o, c]);
    i = c + 1;
  }
  return { open, close, elems };
}

function findAnchor(s) {
  for (const [o, c] of actorElems(s).elems) {
    const obj = JSON.parse(s.slice(o, c + 1));
    if (obj.Name === ANCHOR) return { o, c, obj };
  }
  return null;
}

function emptyAnchor(loc, rot) {
  return {
    Class: 'AActor',
    Components: [{
      Class: 'USceneComponent', Name: 'DefaultSceneRoot', Parent: '', ParentActor: '',
      Properties: {
        Transform: { Location: loc, Rotation: rot || { Pitch: 0, Roll: 0, Yaw: 0 }, Scale: { X: 1, Y: 1, Z: 1 } },
        bAutoActivate: true, bHiddenInGame: false, bVisible: true,
      },
    }],
    Name: ANCHOR,
    Properties: { FolderPath: 'BattleArena', ScriptPath: '', bActorEnableCollision: false },
  };
}

function rootTransform(actor) {
  const root = (actor.Components || []).find(c => c.Name === 'DefaultSceneRoot') || (actor.Components || [])[0];
  return root && root.Properties && root.Properties.Transform;
}

function replaceAnchor(newObj) {
  const found = findAnchor(text);
  const body = JSON.stringify(newObj, null, 4);
  if (found) {
    text = text.slice(0, found.o) + body + text.slice(found.c + 1);
  } else {
    const { close, elems } = actorElems(text);
    const insertAt = elems.length ? elems[elems.length - 1][1] + 1 : close;
    text = text.slice(0, insertAt) + (elems.length ? ',\n' : '\n') + body + '\n' + text.slice(insertAt);
  }
  JSON.parse(text);
  fs.writeFileSync(sceneArg, text);
}

function countArena(actor) {
  return (actor.Components || []).filter(c => /^EvoArena/.test(c.Name || '')).length;
}

if (cmd === 'anchor') {
  const found = findAnchor(text);
  if (found) { console.log(`${ANCHOR} already exists (${countArena(found.obj)} arena components)`); process.exit(0); }
  replaceAnchor(emptyAnchor(DEFAULT_LOC));
  console.log(`added empty ${ANCHOR} at (${DEFAULT_LOC.X}, ${DEFAULT_LOC.Y}, ${DEFAULT_LOC.Z})`);
} else if (cmd === 'reset') {
  const found = findAnchor(text);
  const t = found && rootTransform(found.obj);
  replaceAnchor(emptyAnchor(t ? t.Location : DEFAULT_LOC, t && t.Rotation));
  console.log(`${ANCHOR} emptied — run PIE once to rebake, then merge`);
} else if (cmd === 'merge') {
  if (!fs.existsSync(BAKE)) { console.error('no bake file: ' + BAKE + ' (run PIE once with an empty anchor)'); process.exit(1); }
  const baked = JSON.parse(fs.readFileSync(BAKE, 'utf8'));
  if (baked.Name !== ANCHOR) { console.error(`bake file is actor '${baked.Name}', expected ${ANCHOR}`); process.exit(1); }
  const n = countArena(baked);
  if (n === 0) { console.error('bake file has no EvoArena components'); process.exit(1); }
  // 진화 0~3단계 블록아웃 도형(shape)은 에디터에서 메시와 겹쳐 보이므로 숨긴 채 저장한다.
  // 실행 중에는 Arena.ApplyEvo가 단계에 맞춰 다시 켠다
  let hidden = 0;
  for (const c of baked.Components) {
    if (/^EvoArena_[a-z]+_shape/.test(c.Name || '') && c.Properties) { c.Properties.bVisible = false; hidden++; }
  }
  replaceAnchor(baked);
  console.log(`merged ${ANCHOR} with ${n} arena components into ${sceneArg} (${hidden} blockout shapes hidden in editor)`);
} else {
  console.error('unknown command: ' + cmd);
  process.exit(2);
}
