(() => {
  'use strict';

  const $ = (sel, root = document) => root.querySelector(sel);
  const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'fullmec';

  const S = {
    fields: [], groups: [], byId: {}, groupLabel: {},
    values: {}, orig: {},
    rows: {}, tabs: {},
    group: null,
    live: true,
    saved: false,
    built: false,
    busy: false,
    vehicle: { name: '', hash: '' },
    version: '',
    credit: '',
    rebuild: new Set(),
    massNative: true,
    allowRebuild: true,
    applyDelay: 100,
    resultHold: 5000,
    flags: { modelFlags: '440010', handlingFlags: '0', damageFlags: '0', ai: 'AVERAGE', advancedFlags: '40000' },
    sub: 'CCarHandlingData',
    subDefaults: [],
    handling: '',
    handlingWhy: '',
    showHandlingName: true,
    hints: null,
    sug: null,
    hintsOn: true,
    mount: null,
    canManage: false,
    access: [],
    rank: null,
    rankLabel: '',
    metaWaiting: null,
    metaUnlocked: false,
  };

  const el = {
    app: $('#app'), list: $('#list'), tabs: $('#tabs'), empty: $('#empty'),
    tabsWrap: $('#tabsWrap'), tabsPrev: $('#tabsPrev'), tabsNext: $('#tabsNext'),
    search: $('#search'), live: $('#live'), drive: $('#drive'), opac: $('#opac'),
    docs: $('#docs'), onlyChanged: $('#onlyChanged'), hints: $('#hints'), helpHints: $('#helpHints'),
    liveSw: $('#liveSw'),
    veh: $('#vehName'), credit: $('#credit'), chip: $('#savedChip'), chg: $('#chgChip'), del: $('#btnDelete'),
    rank: $('#rankChip'), calibrate: $('#btnCalibrate'), tuneChip: $('#tuneChip'),
    log: $('#logBox'), logList: $('#logList'), logSum: $('#logSummary'), logToggle: $('#logToggle'),
    toast: $('#toast'), help: $('#help'),
    bar: $('#rebuildBar'), barTxt: $('#rebuildTxt'), rebuild: $('#btnRebuild'),
    mount: $('#mountBar'), mountTxt: $('#mountTxt'), mountRebuild: $('#btnMountRebuild'),
    res: $('#resultBox'), resTitle: $('#resTitle'), resClose: $('#resClose'),
    resNow: $('#resNow'), resLater: $('#resLater'), resHint: $('#resHint'), resRebuild: $('#resRebuild'),
    xmlBox: $('#xmlBox'), xmlText: $('#xmlText'),
    metaBox: $('#metaBox'), metaInfo: $('#metaInfo'), metaText: $('#metaText'),
    metaReload: $('#metaReload'), metaSaveFile: $('#metaSaveFile'), metaCopy: $('#metaCopy'),
    metaLock: $('#metaLock'), metaLockNote: $('#metaLockNote'),
    hname: $('#hname'), fModel: $('#fModel'), fHandling: $('#fHandling'),
    fDamage: $('#fDamage'), fAi: $('#fAi'), fAdv: $('#fAdv'),
    access: $('#access'), accInput: $('#accInput'), accBtn: $('#accBtn'),
    accOwners: $('#accOwners'), accUsers: $('#accUsers'), accCount: $('#accCount'),
  };

  // ------------------------------------------------------------ comunicação com o jogo

  let requests = Promise.resolve();
  function post(name, data) {
    const body = JSON.stringify(data || {});
    requests = requests.then(() => fetch(`https://${RES}/${name}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json; charset=UTF-8' },
      body,
    }).then((r) => r.json()).catch(() => null));
    return requests;
  }

  // ------------------------------------------------------------ utilidades

  const clampField = (f, v) => {
    v = Number(v);
    if (!isFinite(v)) return null;
    return Math.min(f.max, Math.max(f.min, v));
  };

  const round6 = (n) => Math.round(n * 1e6) / 1e6;
  const fmt = (n) => String(parseFloat(Number(n).toFixed(4)));
  const same = (a, b) => Math.abs(a - b) < 1e-5;
  const norm = (s) => String(s).toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');

  // 100 -> "0,1s", 1000 -> "1s" (toFixed(0) mostrava "0s" para qualquer coisa abaixo de 1s)
  const fmtMs = (ms) => `${(Math.round(ms / 100) / 10).toString().replace('.', ',').replace(/,0$/, '')}s`;

  // aceita "0,34" e "1.200,5" tanto quanto "0.34"
  const parseNum = (s) => {
    s = String(s).trim().replace(/\s/g, '');
    if (s.indexOf(',') > -1) s = s.replace(/\./g, '').replace(',', '.');
    return parseFloat(s);
  };

  let toastTimer = null;
  function toast(text, kind) {
    el.toast.textContent = text;
    el.toast.className = `toast show ${kind || ''}`;
    clearTimeout(toastTimer);
    // mensagem longa (ex.: aviso de escrita bloqueada pelo FiveM) fica mais tempo na tela
    const ms = Math.min(12000, 2800 + Math.max(0, String(text).length - 80) * 45);
    toastTimer = setTimeout(() => { el.toast.className = 'toast'; }, ms);
  }

  // NUI não tem janela de confirmação do navegador: o botão pede dois cliques.
  function confirmTwice(node, question, action) {
    const original = node.textContent;
    if (node.dataset.armed === '1') {
      node.dataset.armed = '0';
      node.classList.remove('confirm');
      node.textContent = original;
      action();
      return;
    }
    node.dataset.armed = '1';
    node.classList.add('confirm');
    node.textContent = question;
    setTimeout(() => {
      if (node.dataset.armed !== '1') return;
      node.dataset.armed = '0';
      node.classList.remove('confirm');
      node.textContent = original;
    }, 4000);
  }

  // ------------------------------------------------------------ envio em lote (não trava o jogo)

  let pending = {};
  let timer = null;
  let scheduled = false;

  function queue(id, v) {
    pending[id] = v;
    if (S.applyDelay <= 0) {
      if (!scheduled) {
        scheduled = true;
        queueMicrotask(() => { scheduled = false; flush(); });
      }
      return;
    }
    clearTimeout(timer);
    timer = setTimeout(flush, S.applyDelay);
  }

  function flush() {
    clearTimeout(timer);
    timer = null;
    const values = pending;
    pending = {};
    if (Object.keys(values).length) post('apply', { values });
  }

  function dropQueue() {
    clearTimeout(timer);
    timer = null;
    pending = {};
  }

  // ------------------------------------------------------------ construção do menu

  function build() {
    el.tabs.innerHTML = '';
    el.list.innerHTML = '';
    S.rows = {};
    S.tabs = {};

    S.groups.forEach((g, i) => {
      const b = document.createElement('button');
      b.className = 'tab';
      b.type = 'button';
      b.textContent = g.short || g.label;
      b.title = g.label;
      b.addEventListener('click', () => selectGroup(g.id));
      el.tabs.appendChild(b);
      S.tabs[g.id] = b;
      S.groupLabel[g.id] = g.label;
      if (i === 0) S.group = g.id;
    });

    // aba da gerência: cadastrar/remover quem pode usar o FULLMEC (showManageTabs esconde)
    {
      const b = document.createElement('button');
      b.className = 'tab';
      b.type = 'button';
      b.textContent = 'Acesso';
      b.title = 'Quem pode usar o FULLMEC';
      b.addEventListener('click', () => selectGroup(ACC));
      el.tabs.appendChild(b);
      S.tabs[ACC] = b;
    }

    // abas dos outros arquivos do pack do carro (editam o arquivo de verdade, com backup)
    [[VEH, 'vehicles', 'vehicles.meta — entrada deste carro no arquivo do pack'],
     [COL, 'carcols', 'carcols.meta — kits, cores e sirenes do pack deste carro']].forEach(([id, label, title]) => {
      const b = document.createElement('button');
      b.className = 'tab';
      b.type = 'button';
      b.textContent = label;
      b.title = title;
      b.addEventListener('click', () => selectGroup(id));
      el.tabs.appendChild(b);
      S.tabs[id] = b;
    });

    const frag = document.createDocumentFragment();

    S.fields.forEach((f) => {
      const isMeta = isMetaField(f);
      const row = document.createElement('div');
      row.className = isMeta ? 'row meta' : 'row';
      row.dataset.group = f.group;
      row.dataset.q = norm(`${f.label} ${f.key} ${f.desc} ${f.tip}`);

      // linha 1: nome + valor (mostra o número; clicar nele deixa digitar um exato)
      const r1 = document.createElement('div');
      r1.className = 'r1';

      const label = document.createElement('label');
      label.textContent = f.label;
      label.htmlFor = `s_${f.id}`;

      const num = document.createElement('input');
      num.type = 'text';
      num.inputMode = 'decimal';
      num.id = `n_${f.id}`;
      num.className = 'num';
      num.autocomplete = 'off';
      num.spellcheck = false;
      num.title = 'Clique para digitar um valor exato';

      const unit = document.createElement('span');
      unit.className = 'unit';
      unit.textContent = f.unit || '';

      const pend = document.createElement('span');
      pend.className = 'pend';
      pend.textContent = isMeta ? 'meta' : 'recria';
      pend.title = isMeta
        ? 'Só vale pelo arquivo: salve e reinicie o FULLMEC (ou respawne o carro)'
        : 'Mexeu aqui e o carro só muda de verdade depois de "Recriar carro"';

      const rst = document.createElement('button');
      rst.className = 'rst';
      rst.type = 'button';
      rst.title = 'Voltar este ajuste ao valor original';
      rst.textContent = '\u21BA';

      const info = document.createElement('button');
      info.className = 'info';
      info.type = 'button';
      info.title = 'O que este ajuste faz?';
      info.textContent = '?';

      r1.append(label, pend, num, unit, rst, info);

      // linha 2: o slider é o controle. −/+ dos lados e as travas escritas embaixo
      const r2 = document.createElement('div');
      r2.className = 'r2';

      const minus = document.createElement('button');
      minus.className = 'stp minus';
      minus.type = 'button';
      minus.textContent = '\u2212';
      minus.title = `Diminuir de ${fmt(f.step)} em ${fmt(f.step)} (segure para ir contínuo)`;

      const plus = document.createElement('button');
      plus.className = 'stp plus';
      plus.type = 'button';
      plus.textContent = '+';
      plus.title = `Aumentar de ${fmt(f.step)} em ${fmt(f.step)} (segure para ir contínuo)`;

      const rng = document.createElement('input');
      rng.type = 'range';
      rng.className = 'rng';
      rng.id = `s_${f.id}`;
      rng.min = f.min;
      rng.max = f.max;
      rng.step = f.step;
      rng.title = `Travas: ${fmt(f.min)} até ${fmt(f.max)}`;

      const tick = document.createElement('span');
      tick.className = 'tick';
      tick.title = 'Valor original do carro';

      // faixa de DICA: onde os números dos carros REAIS desta classe ficam (hints.lua).
      // Vem ANTES do input no DOM, então ela fica por trás do trilho e do botão branco,
      // e as três são pointer-events: none no CSS — não dá para arrastar nem clicar nela.
      // Não limita nada: o limite continua sendo o min/max do config.
      const halo = document.createElement('div');
      halo.className = 'halo';
      const hband = document.createElement('div');
      hband.className = 'hband';
      const hmed = document.createElement('div');
      hmed.className = 'hmed';

      // sugestão do CARRO REAL (realistic.lua): linha no alvo + faixa da margem para os dois
      // lados. Também é fundo, também não recebe mouse, também não trava nada.
      const sband = document.createElement('div');
      sband.className = 'sband';
      const sline = document.createElement('div');
      sline.className = 'sline';

      const lo = document.createElement('span');
      lo.className = 'lo';
      lo.textContent = fmt(f.min);

      const hi = document.createElement('span');
      hi.className = 'hi';
      hi.textContent = fmt(f.max);

      const track = document.createElement('div');
      track.className = 'track';
      track.append(halo, hband, hmed, sband, sline, rng, tick, lo, hi);

      r2.append(minus, track, plus);

      // grupo (só aparece quando você está buscando)
      const grp = document.createElement('p');
      grp.className = 'grp';
      grp.textContent = S.groupLabel[f.group] || f.group;

      // explicação
      const doc = document.createElement('div');
      doc.className = 'doc';
      const desc = document.createElement('p');
      desc.className = 'desc';
      desc.textContent = f.desc;
      const tip = document.createElement('p');
      tip.className = 'tip';
      tip.textContent = f.tip;
      const bounds = document.createElement('p');
      bounds.className = 'bounds';
      bounds.textContent = `Travas: ${fmt(f.min)} até ${fmt(f.max)}`;
      const hz = document.createElement('p');
      hz.className = 'hintz hidden';
      const sz = document.createElement('p');
      sz.className = 'sugz hidden';
      doc.append(desc, tip, bounds, hz, sz);

      if (isMeta) {
        const note = document.createElement('p');
        note.className = 'bounds';
        note.textContent = `Fica no SubHandlingData (${f.cls}), que o jogo não expõe para o script: Salvar grava no data/handling.meta e o valor vale quando o veículo nascer (respawn ou restart FULLMEC).`;
        doc.append(note);
      }

      row.append(r1, r2, grp, doc);
      frag.appendChild(row);

      S.rows[f.id] = { row, r1, rng, num, tick, rst, info, minus, plus, grp, doc, halo, hband, hmed, hz, sband, sline, sz };

      // eventos
      rng.addEventListener('input', () => setVal(f.id, rng.value, true));
      num.addEventListener('change', () => commitNum(f, num));
      num.addEventListener('blur', () => commitNum(f, num));
      num.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); num.blur(); } });
      num.addEventListener('wheel', (e) => {
        if (document.activeElement !== num) return;
        e.preventDefault();
        nudge(f, e.deltaY < 0 ? 1 : -1);
      }, { passive: false });

      holdRepeat(minus, () => nudge(f, -1));
      holdRepeat(plus, () => nudge(f, 1));

      rst.addEventListener('click', () => {
        if (S.orig[f.id] !== undefined) setVal(f.id, S.orig[f.id], true);
      });
      info.addEventListener('click', () => row.classList.toggle('open'));
    });

    el.list.appendChild(frag);
    S.built = true;
    showMotoTab(S.sub === 'CBikeHandlingData');
    showManageTabs(S.canManage);
    selectGroup(S.group);
  }

  function commitNum(f, num) {
    const n = parseNum(num.value);
    if (!isFinite(n)) { refreshRow(f.id); return; }
    const c = clampField(f, n);
    num.value = fmt(c);
    if (!same(c, S.values[f.id])) setVal(f.id, c, true);
  }

  function nudge(f, dir) {
    const cur = S.values[f.id];
    if (cur === undefined) return;
    const step = f.kind === 'int' ? Math.max(1, Math.round(f.step || 1)) : (f.step || 0.01);
    setVal(f.id, round6(cur + dir * step), true);
  }

  // segura o botão e ele continua ajustando (útil em faixa grande, tipo valor do carro)
  function holdRepeat(node, fn) {
    let delay = null;
    let repeat = null;

    const stop = () => { clearTimeout(delay); clearInterval(repeat); delay = repeat = null; };
    const start = (e) => {
      if (e.button !== undefined && e.button !== 0) return;
      e.preventDefault();
      fn();
      delay = setTimeout(() => { repeat = setInterval(fn, 60); }, 350);
    };

    node.addEventListener('pointerdown', start);
    node.addEventListener('pointerup', stop);
    node.addEventListener('pointerleave', stop);
    node.addEventListener('pointercancel', stop);
    node.addEventListener('contextmenu', (e) => e.preventDefault());
  }

  const ACC = '__access';
  const VEH = '__vehicles';
  const COL = '__carcols';
  const MOTO = 'moto';
  const META_KIND = { [VEH]: 'vehicles', [COL]: 'carcols' };

  // a aba Moto são sliders do bloco da moto: num carro ela só confundiria
  function showMotoTab(on) {
    const t = S.tabs[MOTO];
    if (!t) return;
    t.classList.toggle('hidden', !on);
    if (!on && S.group === MOTO) {
      S.group = S.groups[0] ? S.groups[0].id : null;
      Object.keys(S.tabs).forEach((k) => S.tabs[k].classList.toggle('on', k === S.group));
    }
    tabsArrows();
  }

  // gerência = aba Acesso + vehicles.meta + carcols.meta (escrevem no que é do servidor)
  function showManageTabs(on) {
    [ACC, VEH, COL].forEach((id) => {
      const t = S.tabs[id];
      if (t) t.classList.toggle('hidden', !on);
      if (!on && S.group === id) S.group = S.groups[0] ? S.groups[0].id : null;
    });
    Object.keys(S.tabs).forEach((k) => S.tabs[k].classList.toggle('on', k === S.group));
    tabsArrows();
  }

  // a barra de abas não cabe inteira em 1080p: rola na horizontal, com seta só do lado
  // que ainda tem aba escondida.
  function tabsArrows() {
    const max = el.tabs.scrollWidth - el.tabs.clientWidth;
    const over = max > 2;
    el.tabsPrev.classList.toggle('hidden', !over || el.tabs.scrollLeft <= 2);
    el.tabsNext.classList.toggle('hidden', !over || el.tabs.scrollLeft >= max - 2);
  }

  function centerTab(id) {
    const t = S.tabs[id];
    if (!t || !el.tabs.clientWidth) return;
    const max = el.tabs.scrollWidth - el.tabs.clientWidth;
    el.tabs.scrollLeft = Math.max(0, Math.min(t.offsetLeft - (el.tabs.clientWidth - t.offsetWidth) / 2, max));
  }

  function scrollTabs(dir) {
    el.tabs.scrollBy({ left: dir * Math.max(140, el.tabs.clientWidth * 0.7), behavior: 'smooth' });
  }

  // Pede o conteúdo do arquivo ao client/servidor. A resposta chega no message 'metaData'.
  function syncMetaControls() {
    const loaded = !S.metaWaiting && el.metaText.value !== '';
    el.metaText.disabled = !S.metaUnlocked || !!S.metaWaiting;
    el.metaSaveFile.disabled = !(S.metaUnlocked && loaded);
  }

  // A aba escreve no arquivo real do pack: sempre começa bloqueada, e cada leitura ou
  // gravação bloqueia de novo (liberar = 1 confirmação, gravar = outra).
  function setMetaLock(unlocked) {
    S.metaUnlocked = !!unlocked;
    el.metaLock.textContent = S.metaUnlocked ? 'Travar edição' : 'Liberar edição';
    el.metaLock.classList.toggle('unlocked', S.metaUnlocked);
    el.metaLockNote.textContent = S.metaUnlocked
      ? 'Edição liberada. Ao Salvar você confirma de novo, e depois disso volta a bloquear.'
      : 'Bloqueado por padrão: isto escreve no arquivo real do pack. Confirme para liberar a edição e confirme de novo no Salvar.';
    syncMetaControls();
  }

  function loadMeta(kind) {
    S.metaWaiting = kind;
    S.metaUnlocked = false;
    el.metaInfo.textContent = `Lendo ${kind}.meta do resource do carro...`;
    el.metaText.value = '';
    setMetaLock(false);
    post('metaGet', { kind });
    setTimeout(() => {
      if (S.metaWaiting === kind) {
        S.metaWaiting = null;
        el.metaInfo.textContent = `O servidor não respondeu o ${kind}.meta. Confira se o FULLMEC está rodando e recarregue.`;
        syncMetaControls();
      }
    }, 8000);
  }

  function selectGroup(id) {
    S.group = id;
    const isAccess = id === ACC;
    const metaKind = META_KIND[id] || null;

    Object.keys(S.tabs).forEach((k) => S.tabs[k].classList.toggle('on', k === id));
    centerTab(id);
    tabsArrows();
    el.app.classList.toggle('access-mode', isAccess || !!metaKind);
    el.access.classList.toggle('hidden', !isAccess);
    el.xmlBox.classList.add('hidden');

    if (metaKind) {
      el.list.classList.add('hidden');
      el.empty.classList.add('hidden');
      el.metaBox.classList.remove('hidden');
      loadMeta(metaKind);
      return;
    }

    el.metaBox.classList.add('hidden');

    if (isAccess) {
      el.list.classList.add('hidden');
      el.empty.classList.add('hidden');
      renderAccess();
      return;
    }

    el.list.classList.remove('hidden');
    applyFilter();
    el.list.scrollTop = 0;
  }

  function applyFilter() {
    const q = norm(el.search.value.trim());
    const only = el.onlyChanged.checked;
    el.app.classList.toggle('searching', !!q);

    let visible = 0;
    Object.keys(S.rows).forEach((id) => {
      const r = S.rows[id].row;
      const inGroup = q || only ? true : r.dataset.group === S.group;
      const match = !q || r.dataset.q.includes(q);
      const changed = !only || isChanged(id);
      const show = inGroup && match && changed;
      r.classList.toggle('hidden', !show);
      if (show) visible++;
    });

    el.empty.classList.toggle('hidden', visible > 0);
    if (visible === 0) {
      el.empty.textContent = q ? 'Nenhum ajuste encontrado para essa busca.'
        : only ? 'Você ainda não mexeu em nenhum ajuste.' : 'Nada nesta aba.';
    }
  }

  const isChanged = (id) => S.orig[id] !== undefined && S.values[id] !== undefined && !same(S.values[id], S.orig[id]);

  // O jogo monta o câmbio (CTransmission) no 1º frame do veículo, então mexer nesses campos
  // pelo handling não muda o carro na hora — só depois de "Recriar carro".
  // Sem a native de massa neste client, o mesmo vale para o peso.
  // rebuiltAt guarda os valores que o carro ganhou quando foi recriado: enquanto você não
  // mexer de novo neles, não precisa recriar outra vez.
  let rebuiltAt = null;

  function needsRebuild(f) {
    if (!f) return false;
    const critico = S.rebuild.has(f.key) || (f.key === 'fMass' && S.massNative === false);
    if (!critico) return false;
    if (rebuiltAt && same(Number(rebuiltAt[f.id]), Number(S.values[f.id]))) return false;
    return true;
  }

  // Campo de SubHandlingData (CCarHandlingData do carro, CBikeHandlingData da moto): não tem
  // native, então só entra no veículo pelo arquivo (Salvar + restart FULLMEC / respawn).
  const isMetaField = (f) => !!f && !!f.cls && f.cls !== 'CHandlingData';

  // ------------------------------------------------------------ valores

  function ratio(f, v) {
    return Math.min(1, Math.max(0, (v - f.min) / (f.max - f.min)));
  }

  // ------------------------------------------------------------ a faixa de DICA
  // Vem de hints.lua: a zona onde os carros REAIS da classe deste veículo ficam, medida nos
  // arquivos do servidor. Não trava, não limita, não recebe mouse. Só leitura.
  const hintClass = () => (S.hints ? String(S.hints.label || `classe ${S.hints.class}`) : '');

  function hintSay(h, v) {
    if (v < h.lo - 1e-9 || v > h.hi + 1e-9) return 'fora da faixa dos carros reais desta classe — balancear';
    if (v < h.t25 - 1e-9) return 'abaixo da zona típica — vale subir';
    if (v > h.t75 + 1e-9) return 'acima da zona típica — vale descer';
    return 'dentro da zona típica — pode manter';
  }

  // Zona estreita demais (peso de moto: 225..250 kg dentro de uma barra de 200..15000) some no
  // trilho. Alargamos a volta da MEDIANA, não da borda: a posição continua sendo a real.
  function hintSpan(a, b) {
    const MIN = 0.014;
    if (b - a >= MIN) return [a, b];
    const c = (a + b) / 2;
    const lo = Math.max(0, c - MIN / 2);
    return [lo, Math.min(1, lo + MIN)];
  }

  function refreshHint(id, f, r, v) {
    const h = S.hints && S.hints.fields ? S.hints.fields[id] : null;
    if (!(S.hints && S.hintsOn) || !h) {
      r.halo.style.display = 'none';
      r.hband.style.display = 'none';
      r.hmed.style.display = 'none';
      r.hz.classList.add('hidden');
      r.hz.textContent = '';
      r.row.classList.remove('hfar');
      r.rng.title = `Travas: ${fmt(f.min)} até ${fmt(f.max)}`;
      return;
    }

    const wide = (Number(S.hints.bands) || 2) >= 2;
    const ha = hintSpan(ratio(f, h.lo), ratio(f, h.hi));
    const ta = hintSpan(ratio(f, h.t25), ratio(f, h.t75));
    r.halo.style.setProperty('--a', ha[0]);
    r.halo.style.setProperty('--w', ha[1] - ha[0]);
    r.halo.style.display = wide ? '' : 'none';
    r.hband.style.setProperty('--a', ta[0]);
    r.hband.style.setProperty('--w', ta[1] - ta[0]);
    r.hband.style.display = '';
    r.hmed.style.setProperty('--m', ratio(f, h.med));
    r.hmed.style.display = wide ? '' : 'none';
    r.row.classList.toggle('hfar', v < h.t25 - 1e-9 || v > h.t75 + 1e-9);

    const u = f.unit ? ` ${f.unit}` : '';
    r.hz.textContent = `Dica (${hintClass()}, ${h.cars} carros reais medidos): zona típica ${fmt(h.t25)}${u} `
      + `a ${fmt(h.t75)}${u}, mediana ${fmt(h.med)}${u}, na rua ${fmt(h.lo)}${u} a ${fmt(h.hi)}${u}. `
      + `Seu valor ${fmt(v)}${u}: ${hintSay(h, v)}. É referência, não limite — a trava continua ${fmt(f.min)} a ${fmt(f.max)}.`;
    r.hz.classList.remove('hidden');
    r.rng.title = `Travas: ${fmt(f.min)} até ${fmt(f.max)} · zona típica dos ${hintClass()} reais: `
      + `${fmt(h.t25)} a ${fmt(h.t75)} (mediana ${fmt(h.med)}) · seu valor: ${hintSay(h, v)}`;
  }

  // ------------------------------------------------------------ a SUGESTÃO do carro real
  // Vem de realistic.lua (pesquisa "realistic handling <nome>" + ficha do fabricante). O
  // número que a ficha entrega vem dela; o que ela não entrega, o client põe na mediana da
  // classe e diz isso no "de onde". A faixa é a margem do config para OS DOIS LADOS.
  // Nada aqui escreve valor, arrasta slider ou grava arquivo: é leitura, como a dica de classe.
  function sugVerdict(s, v) {
    if (v < s.lo - 1e-9) return 'abaixo da sugestão — dá para subir';
    if (v > s.hi + 1e-9) return 'acima da sugestão — dá para descer';
    return 'dentro da margem da sugestão — bate com o carro real';
  }

  function refreshSug(id, f, r, v) {
    const sg = S.sug && S.sug.campos ? S.sug.campos[id] : null;
    if (!S.hintsOn || !sg || !isFinite(sg.alvo)) {
      r.sband.style.display = 'none';
      r.sline.style.display = 'none';
      r.sz.classList.add('hidden');
      r.sz.textContent = '';
      return;
    }

    const sp = hintSpan(ratio(f, sg.lo), ratio(f, sg.hi));
    r.sband.style.setProperty('--a', sp[0]);
    r.sband.style.setProperty('--w', sp[1] - sp[0]);
    r.sband.style.display = '';
    r.sline.style.setProperty('--m', ratio(f, sg.alvo));
    r.sline.style.display = '';

    const u = f.unit ? ` ${f.unit}` : '';
    const margem = Math.round((Number(S.sug.margem) || 0.1) * 100);
    const conf = (S.sug.conf === undefined || S.sug.conf === null) ? '?' : S.sug.conf;
    const partes = [`Sugestão (${S.sug.ref || 'carro real'}, ${conf}% parecido): `
      + `${fmt(sg.alvo)}${u} ±${margem}% = ${fmt(sg.lo)}${u} a ${fmt(sg.hi)}${u}`];
    if (isFinite(sg.orig)) partes.push(`o carro nasceu com ${fmt(sg.orig)}${u}`);
    partes.push(`de onde: ${sg.de}`);
    partes.push(`seu valor ${fmt(v)}${u}: ${sugVerdict(sg, v)}`);
    r.sz.textContent = `${partes.join(' · ')}. É dica: nada é aplicado por causa disso.`;
    r.sz.classList.remove('hidden');
  }

  function refreshRow(id) {
    const f = S.byId[id];
    const r = S.rows[id];
    if (!f || !r) return;
    const v = S.values[id];
    if (v === undefined) return;

    r.rng.value = v;
    if (document.activeElement !== r.num) r.num.value = fmt(v);
    r.rng.style.setProperty('--p', `calc(8px + (100% - 16px) * ${ratio(f, v)})`);

    const o = S.orig[id];
    if (o !== undefined) {
      r.tick.style.setProperty('--o', ratio(f, o));
      r.tick.style.display = '';
    } else {
      r.tick.style.display = 'none';
    }
    r.row.classList.toggle('mod', isChanged(id));
    r.row.classList.toggle('wait', needsRebuild(f));
    refreshHint(id, f, r, v);
    refreshSug(id, f, r, v);
  }

  // ------------------------------------------------------------ diagnóstico do carro (barra de logs)
  // Lê o que está nos sliders AGORA e diz, em português, como o carro vai se comportar:
  // muito mole, muito duro, tendência de capotar, freio fraco para o peso, algo bugging.
  // A base de comparação é a faixa medida da classe (hints.lua) e as regras físicas do GTA V.
  
  const DIAG_OK = (t) => ({ k: 'ok', t });
  const DIAG_WARN = (t) => ({ k: 'warn', t });
  const DIAG_BAD = (t) => ({ k: 'bad', t });

  function hintOf(id) {
    return S.hints && S.hints.fields ? S.hints.fields[id] || null : null;
  }

  function fmtPct(n) { return `${Math.round(n)}%`; }

  // posição do valor dentro da faixa típica da classe: -1 = abaixo, 0 = dentro, 1 = acima
  function banda(id, v) {
    const h = hintOf(id);
    if (!h || !isFinite(Number(v))) return null;
    const x = Number(v);
    if (x < h.lo - 1e-9) return { faixa: fmt(h.t25), med: fmt(h.med), lado: -1, h, x };
    if (x > h.hi + 1e-9) return { faixa: fmt(h.t25), med: fmt(h.med), lado: 1, h, x };
    return { faixa: `${fmt(h.t25)}–${fmt(h.t75)}`, med: fmt(h.med), lado: 0, h, x };
  }

  // ---------------- tunagem LSCustoms ----------------
  // O que está instalado no carro agora. Os fatores (motor/freio) vêm do client, que usa os
  // mesmos números do config; aqui só acontece leitura e mensagem, nada limita o arrasto.
  const TUNE_LABEL = { motor: 'motor', freios: 'freios', cambio: 'câmbio', susp: 'suspensão', blind: 'blindagem' };

  function tuneFactors() {
    const fm = S.tuneF && isFinite(Number(S.tuneF.fm)) ? Number(S.tuneF.fm) : 1;
    const fb = S.tuneF && isFinite(Number(S.tuneF.fb)) ? Number(S.tuneF.fb) : 1;
    return { fm, fb };
  }

  function updateTuneChip() {
    if (!el.tuneChip) return;
    const t = S.tune;
    if (!t || !t.available) { el.tuneChip.classList.add('hidden'); return; }
    el.tuneChip.classList.remove('hidden');
    const full = t.full === true;
    el.tuneChip.textContent = full ? 'FULL TUNING' : (t.pct > 0 ? `tunado ${t.pct}%` : 'padrão de fábrica');
    el.tuneChip.classList.toggle('ok', full || t.pct > 0);
    el.tuneChip.classList.toggle('mod', !full && t.pct > 0 && t.pct < 100);
  }

  function computeDiag() {
    const out = [];
    const get = (id) => Number(S.values[id]);
    const className = S.hints ? String(S.hints.label || `classe ${S.hints.class}`) : 'classe sem medidas';

    // ---- tuning instalado primeiro: ele muda o que é "ideal" para este carro
    const t = S.tune;
    if (t && t.available) {
      const parts = t.parts || {};
      const segs = [];
      for (const k of ['motor', 'freios', 'cambio', 'susp', 'blind']) {
        const p = parts[k];
        if (p && isFinite(Number(p.lvl))) segs.push(`${TUNE_LABEL[k]} ${Math.max(0, Math.floor(Number(p.lvl)) + 1)}/${Math.floor(Number(p.max)) + 1}`);
      }
      if (t.turbo) segs.push('turbo ⚡');
      if (segs.length) out.push(DIAG_OK(`LSCustoms: ${t.full === true ? 'FULL TUNING' : `tunado ${t.pct}%`} — ${segs.join(', ')}`));
      const { fm, fb } = tuneFactors();
      const ideal = [];
      const hF = hintOf('fInitialDriveForce');
      const hB = hintOf('fBrakeForce');
      if (hF && fm > 1.001) ideal.push(`força do motor ~${fmt(hF.med * fm)}`);
      if (hB && fb > 1.001) ideal.push(`força do freio ~${fmt(hB.med * fb)}`);
      if (hF && fm > 1.001 && hintOf('fInitialDriveMaxFlatVel')) {
        out.push(DIAG_OK(`com ${t.full === true ? 'FULL TUNING' : 'este tune'}${className === 'classe sem medidas' ? '' : ` para ${className}`}: ${ideal.join(' · ')}`));
      } else if (ideal.length) {
        out.push(DIAG_OK(`com este tune: ${ideal.join(' · ')}`));
      }
    }
    // ---- peso x classe
    const mass = get('fMass');
    const bMass = banda('fMass', mass);
    if (isFinite(mass)) {
      if (!bMass) out.push(DIAG_WARN(`peso ${fmt(mass)} kg — sem medida da classe (${className}) para comparar`));
      else if (bMass.lado < 0) out.push(DIAG_WARN(`peso ${fmt(mass)} kg, LEVE DEMAIS para um ${className} (típico ${bMass.faixa} kg): vai voar nas guias e capotar fácil em curva`));
      else if (bMass.lado > 0) out.push(DIAG_WARN(`peso ${fmt(mass)} kg, PESADO DEMAIS para um ${className} (típico ${bMass.faixa} kg): acelera e freia mal, mas é firme na batida`));
      else out.push(DIAG_OK(`peso ${fmt(mass)} kg, dentro do padrão da classe (${bMass.faixa} kg)`));
    }

    // ---- "quanto o carro vai bater": multiplicador de dano de colisão + peso
    const colDmg = get('fCollisionDamageMult');
    if (isFinite(colDmg)) {
      if (colDmg === 0) out.push(DIAG_BAD('dano de colisão em 0: o carro NÃO AMASSA nem sofre em batida nenhuma (irreal para RP)'));
      else {
        const rel = Math.round(colDmg * 100);
        if (rel > 250) out.push(DIAG_WARN(`batida forte demais: dano de impacto ~${fmtPct(rel)} do padrão — qualquer encosto estraga o carro`));
        else if (rel < 30) out.push(DIAG_WARN(`batida fraca demais: dano de impacto ~${fmtPct(rel)} do padrão — o carro sai andando de qualquer batida`));
        else out.push(DIAG_OK(`batida: dano de impacto ~${fmtPct(rel)} do padrão do jogo, com peso ${isFinite(mass) ? fmt(mass) + ' kg' : '—'}`));
      }
    }

    // ---- motor
    const force = get('fInitialDriveForce');
    const bForce = banda('fInitialDriveForce', force);
    if (bForce) {
      if (bForce.lado > 0) out.push(DIAG_WARN(`força do motor ${fmt(force)}, ALTA para ${className} (típico ${bForce.faixa}): arrancada vai empinar/rabanar — junto com pouco peso o carro capota`));
      else if (bForce.lado < 0) out.push(DIAG_WARN(`força do motor ${fmt(force)}, BAIXA para ${className} (típico ${bForce.faixa}): carro sem alma, ruim em subida e com carga`));
      else out.push(DIAG_OK(`força do motor ${fmt(force)}, padrão da classe (${bForce.faixa})`));
      // com tuning instalado, o alvo sobe junto: diz quanto está do ideal do carro TUNADO
      const { fm } = tuneFactors();
      if (t && t.available && t.pct > 0 && fm > 1.001 && isFinite(force)) {
        const ideal = bForce.h.med * fm;
        const rel = Math.round((force / ideal) * 100);
        if (rel < 75) out.push(DIAG_WARN(`com o tune instalado, o ideal de força é ~${fmt(ideal)} e o carro está em ${fmt(force)} (${rel}% do ideal): sobra tuning sem uso`));
        else if (rel > 135) out.push(DIAG_WARN(`força ${fmt(force)} está ${rel}% do ideal para o tune (${fmt(ideal)}): passou o que o motor aguenta sem patinar/empinar`));
        else out.push(DIAG_OK(`força ${fmt(force)} combina com o tune instalado (ideal ~${fmt(ideal)}, ${rel}% do alvo)`));
      }
    }

    // ---- marchas x velocidade anunciada
    const gears = get('nInitialDriveGears');
    const top = get('fInitialDriveMaxFlatVel');
    const bGears = banda('nInitialDriveGears', gears);
    if (bGears && bGears.lado !== 0) {
      const sent = bGears.lado < 0 ? 'menos marchas que o normal da classe' : 'mais marchas que o normal da classe';
      out.push(DIAG_WARN(`câmbio com ${fmt(gears)} marchas: ${sent} (típico ${bGears.faixa})`));
    }
    if (isFinite(gears) && isFinite(top)) {
      if (top >= 240 && gears <= 4) out.push(DIAG_BAD(`${fmt(gears)} marchas para topo ${fmt(top)} km/h: o câmbio NÃO dá a relação — o carro morre antes do topo`));
      else if (gears >= 7 && top <= 150) out.push(DIAG_WARN(`${fmt(gears)} marchas para topo de ${fmt(top)} km/h: vai CAÇAR MARCHA em cidade, troca sem fim`));
    }
    const up = get('fClutchChangeRateScaleUpShift');
    const dn = get('fClutchChangeRateScaleDownShift');
    if (isFinite(up) && isFinite(dn) && Math.abs(up - dn) > 1.5) out.push(DIAG_WARN(`troca de marcha assimétrica (sobe ${fmt(up)} / desce ${fmt(dn)}): o carro desce de marcha num ritmo totalmente diferente do que sobe`));

    // ---- grip / derrapagem
    const tMax = get('fTractionCurveMax');
    const tMin = get('fTractionCurveMin');
    if (isFinite(tMin) && isFinite(tMax) && tMin > tMax + 1e-9) out.push(DIAG_BAD(`GRIP QUEBRADO: aderência mínima (${fmt(tMin)}) MAIOR que a máxima (${fmt(tMax)}) — o pneu ganha grip derrapando; ajuste uma das duas`));
    else if (isFinite(tMin) && isFinite(tMax) && tMax > 0) {
      const gap = (tMax - tMin) / tMax;
      if (gap > 0.45) out.push(DIAG_WARN(`grip ${fmt(tMax)} com queda para ${fmt(tMin)} (${fmtPct(gap * 100)}): DERRAPA DE REPENTE — não avisa quando o pneu perde`));
    }
    const bGrip = banda('fTractionCurveMax', tMax);
    if (bGrip) {
      if (bGrip.lado < 0) out.push(DIAG_WARN(`grip ${fmt(tMax)}, BAIXO para ${className} (típico ${bGrip.faixa}): desliza fácil, curva escapa`));
      else if (bGrip.lado > 0) out.push(DIAG_WARN(`grip ${fmt(tMax)}, ALTO para ${className} (típico ${bGrip.faixa}): colado no chão, quase não derrapa (carro de slot)`));
      else out.push(DIAG_OK(`grip ${fmt(tMax)}, padrão da classe`));
    }
    const lowSpd = get('fLowSpeedTractionLossMult');
    if (lowSpd > 2) out.push(DIAG_WARN(`patinando na arrancada ${fmt(lowSpd)}: queima pneu em qualquer acelerada (desse jeito não sai do lugar em subida)`));

    // ---- freio x peso (frenagem real depende do peso, não só do número do freio)
    const brake = get('fBrakeForce');
    if (isFinite(brake) && isFinite(mass) && mass > 0) {
      const perTon = brake * 1000 / mass;              // força por tonelada
      const h = hintOf('fBrakeForce');
      const refMass = h ? h.med : null;
      if (refMass && isFinite(get('fBrakeForce'))) {
        const refPerTon = refMass * 1000 / refMass;    // ~ med da própria classe
        const rel = perTon / refPerTon;
        if (rel < 0.6) out.push(DIAG_WARN(`freio FRACO para este peso: força ${fmt(brake)} com ${fmt(mass)} kg (~${fmtPct(rel * 100)} do padrão) — distância de frenagem longa, não segura em descida`));
        else if (rel > 1.8) out.push(DIAG_WARN(`freio FORTE demais para este peso (~${fmtPct(rel * 100)} do padrão): freia de bico — o focinho afunda e a traseira levanta`));
        else out.push(DIAG_OK(`freio coerente com o peso (${fmt(brake)} para ${fmt(mass)} kg)`));
        // com tuning de freio instalado, o alvo sobe: diz quanto está do ideal do carro TUNADO
        const { fb } = tuneFactors();
        if (S.tune && S.tune.available && S.tune.pct > 0 && fb > 1.001 && isFinite(brake)) {
          const idealB = h.med * fb;
          const relB = Math.round((brake / idealB) * 100);
          if (relB < 75) out.push(DIAG_WARN(`com o tune de freio instalado, o ideal é ~${fmt(idealB)} e o carro está em ${fmt(brake)} (${relB}% do ideal)`));
          else out.push(DIAG_OK(`freio ${fmt(brake)} combina com o tune instalado (ideal ~${fmt(idealB)}, ${relB}% do alvo)`));
        }
      }
    }
    const bias = get('fBrakeBiasFront');
    if (isFinite(bias) && bias > 0.75) out.push(DIAG_WARN(`freio ${fmtPct(bias * 100)} na frente: trava o eixo dianteiro — o carro não vira nada freando forte`));
    else if (isFinite(bias) && bias < 0.45) out.push(DIAG_WARN(`freio ${fmtPct(bias * 100)} na frente: traseira trava primeiro — frear forte vira rodopio`));

    // ---- suspensão: mole / dura e pares que não podem brigar
    const susF = get('fSuspensionForce');
    const bSus = banda('fSuspensionForce', susF);
    if (bSus) {
      if (bSus.lado < 0) out.push(DIAG_WARN(`mola ${fmt(susF)}, MOLE DEMAIS para ${className} (típico ${bSus.faixa}): o carro afunda, rola de lado nas curvas e pode raspar o chão`));
      else if (bSus.lado > 0) out.push(DIAG_WARN(`mola ${fmt(susF)}, DURA DEMAIS para ${className} (típico ${bSus.faixa}): fica pulando em buraco, solta o chão em ondulação`));
      else out.push(DIAG_OK(`suspensão ${fmt(susF)}, padrão da classe`));
    }
    const comp = get('fSuspensionCompDamp');
    const reb = get('fSuspensionReboundDamp');
    if (isFinite(comp) && isFinite(reb)) {
      if (reb < comp) out.push(DIAG_BAD(`AMORTECEDOR TROCADO: retorno (${fmt(reb)}) menor que compressão (${fmt(comp)}) — o carro QUICA SEM CONTROLE em buraco (bug clássico)`));
      else if (comp > reb * 1.5) out.push(DIAG_WARN(`amortecedor desproporcional: compressão ${fmt(comp)} x retorno ${fmt(reb)} — mergulho de focinho a cada freio`));
    }
    const upLim = get('fSuspensionUpperLimit');
    const loLim = get('fSuspensionLowerLimit');
    if (isFinite(upLim) && upLim < 0.02) out.push(DIAG_BAD(`curso de suspensão quase zero (para cima ${fmt(upLim)}): a roda não trabalha — qualquer buraco vira batida seca`));
    if (isFinite(loLim) && isFinite(upLim) && Math.abs(loLim) > upLim * 2.5) out.push(DIAG_WARN(`curso desproporcional: ${fmt(upLim)} para cima x ${fmt(loLim)} para baixo — o carro fica com postura estranha`));
    const raise = get('fSuspensionRaise');
    if (isFinite(raise) && raise < -0.05) out.push(DIAG_WARN(`rebaixado ${fmt(raise)} m: lombada e guia curva vão raspar — teste antes de salvar`));
    const rollbar = get('fAntiRollBarForce');
    if (rollbar === 0) out.push(DIAG_WARN('barra estabilizadora em 0: o carro inclina muito nas curvas (parece barco)'));
    const rollF = get('fRollCentreHeightFront');
    const rollR = get('fRollCentreHeightRear');
    if (isFinite(rollF) && isFinite(rollR) && rollF < 0 && rollR < 0) out.push(DIAG_BAD('centro de rolagem negativo nos dois eixos: a carroceria absorve a curva como gelatina (comportamento irreal)'));

    // ---- capotamento
    const comZ = get('vecCentreOfMassOffset_z');
    if (isFinite(comZ) && comZ > 0.2) out.push(DIAG_WARN(`centro de massa ${fmt(comZ)} PARA CIMA: capota fácil — o carro cai de fora na curva`));
    else if (isFinite(comZ) && comZ < -0.4) out.push(DIAG_WARN(`centro de massa ${fmt(comZ)} MUITO abaixo: o carro fica agachado e esfregando o asfalto`));

    // ---- aerodinâmica
    const drag = get('fInitialDragCoeff');
    if (isFinite(drag) && drag > 30) {
      const bDrag = banda('fInitialDragCoeff', drag);
      out.push(DIAG_WARN(`arrasto do ar ${fmt(drag)} é um freio de aerofólio: velocidade morta (típico da classe: ${bDrag ? bDrag.faixa : 'sem medida'})`));
    }
    const df = get('fDownforceModifier');
    if (isFinite(df) && df > 2.5) out.push(DIAG_WARN(`downforce ${fmt(df)}: só faz sentido em carro de corrida — em lombada o carro cola no chão e para`));

    // ---- dano
    const engDmg = get('fEngineDamageMult');
    if (isFinite(engDmg) && engDmg > 3) out.push(DIAG_WARN(`dano no motor ${fmt(engDmg)}x: motor fumega na primeira pancada — para corridas isso é traição`));
    const wDmg = get('fWeaponDamageMult');
    if (isFinite(wDmg) && wDmg === 0) out.push(DIAG_WARN('dano de tiro em 0: carro imune a bala — servidores costumam ter sistema próprio que ignora isto'));

    if (out.length === 0) out.push(DIAG_OK(`conjunto coerente para ${className}.`));
    return out;
  }

  function runDiag() {
    if (!el.log || !el.logList) return;
    const linhas = computeDiag();
    el.logList.innerHTML = '';
    linhas.forEach((l) => {
      const li = document.createElement('li');
      li.className = `log-${l.k}`;
      li.textContent = l.t;
      el.logList.appendChild(li);
    });
    const ruins = linhas.filter((l) => l.k !== 'ok').length;
    el.logSum.textContent = ruins ? `${ruins} observaç${ruins === 1 ? 'ão' : 'ões'}` : 'tudo coerente';
    el.logSum.className = `log-sum ${ruins ? 'hot' : 'cold'}`;
  }

  function refreshSummary() {
    let changed = 0;
    let waiting = 0;

    S.groups.forEach((g) => {
      let any = 0;
      S.fields.forEach((f) => {
        if (f.group !== g.id || !isChanged(f.id)) return;
        any++;
        changed++;
        if (needsRebuild(f)) waiting++;
      });
      S.tabs[g.id].classList.toggle('mod', any > 0);
      S.tabs[g.id].title = any ? `${g.label} · ${any} alterado${any > 1 ? 's' : ''}` : g.label;
    });

    el.chg.textContent = `${changed} alterado${changed === 1 ? '' : 's'}`;
    el.chg.classList.toggle('hidden', changed === 0);

    if (waiting > 0) {
      el.barTxt.textContent = `${waiting} ajuste${waiting > 1 ? 's' : ''} recria o carro sozinho (você continua dentro; placa, tuning e cores vão junto).`;
      el.bar.classList.remove('hidden');
    } else {
      el.bar.classList.add('hidden');
      el.rebuild.dataset.armed = '0';
      el.rebuild.classList.remove('confirm');
      el.rebuild.textContent = 'Recriar carro';
    }

    runDiag();
  }

  // O que o jogo montou para ESTE carro x o tune salvo. data/handling.meta é lido no start do
  // FULLMEC: se o tune foi salvo depois, o arquivo está certo mas o jogo ainda usa o outro.
  function showMount() {
    const m = S.mount;
    const ruim = !!m && m.ok === false;
    el.mount.classList.toggle('hidden', !ruim);
    if (!ruim) return;

    const q = (m.dif || []).slice(0, 3).join(' · ');
    el.mountTxt.textContent = `As natives retornaram valores diferentes do tune${q ? ` (${q})` : ''}. Salve de novo — o FULLMEC recria o carro sozinho para o jogo montar o novo.`;
    el.mount.title = 'Esta comparação verifica campos e o limite de marchas, não mede o desempenho físico. Não reinicie packs com veículos em uso.';
  }

  function setVal(id, raw, send) {
    const f = S.byId[id];
    if (!f) return;
    let n = clampField(f, raw);
    if (n === null) { refreshRow(id); return; }
    n = f.kind === 'int' ? Math.round(n) : round6(n);

    // trava extra: aderência mínima nunca passa da máxima
    if (id === 'fTractionCurveMin' && S.values.fTractionCurveMax !== undefined && n > S.values.fTractionCurveMax) {
      n = S.values.fTractionCurveMax;
    }
    if (id === 'fTractionCurveMax' && S.values.fTractionCurveMin !== undefined && S.values.fTractionCurveMin > n) {
      S.values.fTractionCurveMin = n;
      refreshRow('fTractionCurveMin');
      if (send && S.live) queue('fTractionCurveMin', n);
    }

    S.values[id] = n;
    refreshRow(id);
    refreshSummary();
    if (send && S.live) queue(id, n);
  }

  function setAll(values) {
    Object.keys(values || {}).forEach((id) => {
      if (S.byId[id]) S.values[id] = values[id];
    });
    Object.keys(S.rows).forEach(refreshRow);
    refreshSummary();
  }

  // ------------------------------------------------------------ aba acesso (só donos)

  function accRow(entry) {
    const row = document.createElement('div');
    row.className = entry.kind === 'owner' ? 'acc-row owner' : 'acc-row';

    const dot = document.createElement('span');
    dot.className = entry.online ? 'acc-dot on' : 'acc-dot';
    dot.title = entry.online ? 'Online agora' : 'Offline agora';

    const main = document.createElement('div');
    main.className = 'acc-main';

    const name = document.createElement('div');
    name.className = 'acc-name';
    name.textContent = entry.name || entry.key || '—';

    const ids = document.createElement('div');
    ids.className = 'acc-ids';
    const list = Array.isArray(entry.ids) ? entry.ids : [];
    ids.title = list.join('\n');
    if (entry.kind === 'owner') {
      ids.textContent = 'Dono: sempre tem acesso (ID do servidor)';
    } else {
      const kinds = [];
      list.forEach((id) => {
        const k = String(id).split(':')[0];
        if (kinds.indexOf(k) < 0) kinds.push(k);
      });
      ids.textContent = kinds.join(' · ') || 'identificador guardado';
      if (entry.by) ids.textContent += ` · por ${entry.by}`;
    }

    main.append(name, ids);

    if (entry.kind === 'owner') {
      const tag = document.createElement('span');
      tag.className = 'acc-chip own';
      tag.textContent = 'dono';
      row.append(dot, main, tag);
      return row;
    }

    const chip = document.createElement('span');
    chip.className = entry.online ? 'acc-chip on' : 'acc-chip';
    chip.textContent = entry.online ? 'online' : 'offline';

    const del = document.createElement('button');
    del.className = 'link acc-del';
    del.type = 'button';
    del.textContent = 'remover';
    del.title = `Tirar o acesso de ${entry.name || entry.key}`;
    del.addEventListener('click', () => {
      confirmTwice(del, 'confirmar?', () => {
        del.disabled = true;
        post('accessRemove', { key: entry.key });
      });
    });

    row.append(dot, main, chip, del);
    return row;
  }

  function renderAccess() {
    if (!S.canManage) return;
    const owners = S.access.filter((e) => e.kind === 'owner');
    const users = S.access.filter((e) => e.kind !== 'owner');

    el.accOwners.innerHTML = '';
    el.accUsers.innerHTML = '';

    owners.forEach((e) => el.accOwners.appendChild(accRow(e)));

    if (users.length === 0) {
      const p = document.createElement('p');
      p.className = 'acc-empty';
      p.textContent = 'Ninguém além dos donos e da gerência por nível. Adicione pelo ID ou identificador acima.';
      el.accUsers.appendChild(p);
    } else {
      users.forEach((e) => el.accUsers.appendChild(accRow(e)));
    }

    el.accCount.textContent = users.length
      ? `${users.length} pessoa${users.length > 1 ? 's' : ''}`
      : '';
  }

  let accTimer = null;
  function setAccBusy(on) {
    el.accBtn.disabled = on;
    el.accInput.disabled = on;
    clearTimeout(accTimer);
    if (on) accTimer = setTimeout(() => setAccBusy(false), 4000);
  }

  function addAccess() {
    const input = el.accInput.value.trim();
    if (!input) { el.accInput.focus(); return; }
    setAccBusy(true);
    post('accessAdd', { input });
  }

  // ------------------------------------------------------------ flags / XML

  function readFlags() {
    const clean = (s, d) => {
      s = String(s || '').trim();
      return /^[A-Za-z0-9_]{1,32}$/.test(s) ? s : d;
    };
    S.flags = {
      modelFlags: clean(el.fModel.value, S.flags.modelFlags),
      handlingFlags: clean(el.fHandling.value, S.flags.handlingFlags),
      damageFlags: clean(el.fDamage.value, S.flags.damageFlags),
      ai: clean(el.fAi.value, S.flags.ai),
      advancedFlags: clean(el.fAdv.value, S.flags.advancedFlags),
    };
  }

  function writeFlags() {
    el.fModel.value = S.flags.modelFlags;
    el.fHandling.value = S.flags.handlingFlags;
    el.fDamage.value = S.flags.damageFlags;
    el.fAi.value = S.flags.ai;
    el.fAdv.value = S.flags.advancedFlags;
  }

  const f6 = (n) => Number(n).toFixed(6);

  function buildXml() {
    readFlags();
    const name = (el.hname.value || S.vehicle.name || 'VEHICLE').trim().toUpperCase().replace(/[^A-Z0-9_-]/g, '') || 'VEHICLE';
    const L = [];
    const doneVec = {};

    L.push('<Item type="CHandlingData">');
    L.push(`  <handlingName>${name}</handlingName>`);

    const val = (id, f) => {
      const v = Number(S.values[id]);
      return Number.isFinite(v) ? v : (Number(f.def) || 0);
    };

    S.fields.forEach((f) => {
      if (isMetaField(f)) return;   // vai no bloco de SubHandlingData, mais abaixo
      if (f.kind === 'vec') {
        if (doneVec[f.key]) return;
        doneVec[f.key] = true;
        const g = (a) => val(`${f.key}_${a}`, f);
        L.push(`  <${f.key} x="${f6(g('x'))}" y="${f6(g('y'))}" z="${f6(g('z'))}" />`);
      } else if (f.kind === 'int') {
        L.push(`  <${f.key} value="${Math.round(val(f.id, f))}" />`);
      } else {
        L.push(`  <${f.key} value="${f6(val(f.id, f))}" />`);
      }
    });

    L.push(`  <strModelFlags>${S.flags.modelFlags}</strModelFlags>`);
    L.push(`  <strHandlingFlags>${S.flags.handlingFlags}</strHandlingFlags>`);
    L.push(`  <strDamageFlags>${S.flags.damageFlags}</strDamageFlags>`);
    L.push(`  <AIHandling>${S.flags.ai}</AIHandling>`);
    L.push('  <SubHandlingData>');
    L.push(`    <Item type="${S.sub}">`);

    // junta os padrões do bloco (carro ou moto) com os sliders daquela classe
    const subSeen = {};
    const subList = [];
    (S.subDefaults || []).forEach((c) => {
      if (!c || !c.key || subSeen[c.key]) return;
      subSeen[c.key] = true;
      subList.push({ key: c.key, def: Number(c.value) || 0, field: null });
    });
    S.fields.forEach((f) => {
      if (f.cls !== S.sub) return;
      if (subSeen[f.key]) {
        const item = subList.find((c) => c.key === f.key);
        if (item) item.field = f;
        return;
      }
      subSeen[f.key] = true;
      subList.push({ key: f.key, def: Number(f.def) || 0, field: f });
    });
    subList.forEach((c) => {
      const v = c.field ? val(c.field.id, c.field) : c.def;
      L.push(`      <${c.key} value="${f6(v)}" />`);
    });

    // strAdvancedFlags só existe dentro do bloco de carro
    if (S.sub === 'CCarHandlingData') {
      L.push(`      <strAdvancedFlags>${S.flags.advancedFlags}</strAdvancedFlags>`);
    }
    L.push('    </Item>');
    L.push('    <Item type="NULL" />');
    L.push('    <Item type="NULL" />');
    L.push('  </SubHandlingData>');
    L.push('</Item>');
    return L.join('\n');
  }

  function importXml(text) {
    text = String(text || '').replace(/<\?xml[^>]*\?>/g, '').trim();
    if (!text) { toast('Cole um handling no campo de texto primeiro.', 'warn'); return; }

    const doc = new DOMParser().parseFromString(`<root>${text}</root>`, 'text/xml');
    if (doc.querySelector('parsererror')) { toast('XML inválido. Confira se o trecho está completo.', 'bad'); return; }

    const items = Array.from(doc.getElementsByTagName('Item')).filter((i) => i.getAttribute('type') === 'CHandlingData');
    if (!items.length) { toast('Não achei um bloco CHandlingData nesse texto.', 'bad'); return; }

    const wanted = (S.vehicle.name || '').toUpperCase();
    let item = items.find((i) => {
      const n = i.getElementsByTagName('handlingName')[0];
      return n && n.textContent.trim().toUpperCase() === wanted;
    }) || items[0];

    let count = 0;
    let clamped = 0;

    S.fields.forEach((f) => {
      const node = item.getElementsByTagName(f.key)[0];
      if (!node) return;
      const raw = f.kind === 'vec' ? node.getAttribute(f.axis) : node.getAttribute('value');
      const n = parseFloat(raw);
      if (!isFinite(n)) return;
      const c = clampField(f, n);
      if (!same(c, n)) clamped++;
      setVal(f.id, c, false);
      count++;
    });

    const txt = (tag) => {
      const n = item.getElementsByTagName(tag)[0];
      return n ? n.textContent.trim() : null;
    };
    const fl = {
      modelFlags: txt('strModelFlags'), handlingFlags: txt('strHandlingFlags'),
      damageFlags: txt('strDamageFlags'), ai: txt('AIHandling'), advancedFlags: txt('strAdvancedFlags'),
    };
    Object.keys(fl).forEach((k) => { if (fl[k] && /^[A-Za-z0-9_]{1,32}$/.test(fl[k])) S.flags[k] = fl[k]; });
    writeFlags();

    const nm = txt('handlingName');
    if (nm) el.hname.value = nm;

    toast(`${count} valores importados${clamped ? ` (${clamped} cortados pelas travas)` : ''}. Clique em Atualizar handling para aplicar.`, clamped ? 'warn' : 'ok');
  }

  // ------------------------------------------------------------ resumo do que pegou / o que não pegou

  const RES_MAX = 9;

  function fillList(node, items, emptyText) {
    node.innerHTML = '';
    if (!items.length) {
      const li = document.createElement('li');
      li.className = 'none';
      li.textContent = emptyText;
      node.appendChild(li);
      return;
    }
    items.slice(0, RES_MAX).forEach((f) => {
      const li = document.createElement('li');
      const b = document.createElement('b');
      b.textContent = f.label;
      li.append(b, ` \u2192 ${fmt(S.values[f.id])}`);
      node.appendChild(li);
    });
    if (items.length > RES_MAX) {
      const li = document.createElement('li');
      li.className = 'more';
      li.textContent = `+${items.length - RES_MAX} outro(s)`;
      node.appendChild(li);
    }
  }

  let resTimer = null;

  function showResult(transmission = null) {
    const changed = S.fields.filter((f) => isChanged(f.id));
    const later = changed.filter((f) => needsRebuild(f) || isMetaField(f));
    const now = changed.filter((f) => !needsRebuild(f) && !isMetaField(f));
    const metas = changed.filter(isMetaField).length;
    const rebuilds = later.filter(needsRebuild).length;

    fillList(el.resNow, now, 'Nenhum ajuste pegou no carro ainda.');
    fillList(el.resLater, later, 'Nada — tudo já vale agora.');

    const waitTitle = el.res.querySelector('.rc.wait .rct');
    if (waitTitle) {
      waitTitle.textContent = (metas && rebuilds)
        ? 'Só depois de recriar o carro e salvar o tune'
        : metas
          ? 'Depende de salvar e remontar o arquivo'
          : 'Só depois de recriar o carro';
    }

    const canRebuild = S.allowRebuild;
    const hold = S.resultHold;
    el.resTitle.textContent = !changed.length ? 'Nada para atualizar'
      : !later.length ? `${now.length} ajuste${now.length === 1 ? '' : 's'} aplicado${now.length === 1 ? 'o' : 'os'} no carro`
        : !now.length
          ? (rebuilds ? `Nada pegou agora · ${rebuilds} só recriando` : `${metas} só depois de salvar`)
          : `${now.length} no carro · ${later.length} só depois`;

    const hint = [];
    if (!changed.length) hint.push('Você não mexeu em nenhuma barra.');
    if (now.length) hint.push('O resto já mudou no carro.');
    if (rebuilds) hint.push('Estes campos dependem da física da entidade; a leitura do número não confirma seu efeito.');
    if (metas) hint.push(`Os campos de ${S.sub} são gravados no arquivo. O motor precisa remontar o resource dono; não reinicie packs com veículos em uso.`);
    el.resHint.textContent = hint.join(' ')
      + (hold > 0 ? ` Fecha sozinha em ${(hold / 1000).toFixed(0)} s.` : ' Clique no ✕ para fechar.');

    if (transmission && Number.isFinite(Number(transmission.requested))) {
      const requested = Number(transmission.requested);
      const handling = Number(transmission.handling);
      const highGear = Number(transmission.highGear);
      const currentGear = Number(transmission.currentGear);
      const rpm = Number(transmission.rpm);
      if (Number.isFinite(highGear) && highGear !== requested) {
        el.resHint.textContent += ` Câmbio: solicitado ${requested}; limite efetivo reportado pelo jogo ${highGear}.`;
      } else if (Number.isFinite(handling) && handling !== requested) {
        el.resHint.textContent += ` Câmbio: solicitado ${requested}; handling lida pelo jogo ${handling}.`;
      } else {
        el.resHint.textContent += ` Limite do câmbio aplicado: ${requested} marcha(s).`;
      }
      if (Number.isFinite(currentGear) && currentGear > 0 && Number.isFinite(rpm)) {
        el.resHint.textContent += ` Marcha atual: ${currentGear}/${requested} · RPM ${Math.round(rpm * 100)}%.`;
      }
    }

    if (rebuilds && !canRebuild) {
      el.resHint.textContent = 'Este servidor deixou o "Recriar carro" desligado: use Salvar (ou o XML) para estes campos valerem.';
    }
    el.resRebuild.classList.toggle('hidden', !canRebuild || !rebuilds);

    el.res.style.setProperty('--hold', `${Math.max(hold, 200) / 1000}s`);
    el.res.classList.remove('hidden');
    // elemento novo faz a barrinha começar a contagem do zero, mesmo se a caixa já estava aberta
    const bar = el.res.querySelector('.rbar');
    if (bar) bar.replaceWith(bar.cloneNode(false));
    clearTimeout(resTimer);
    resTimer = hold > 0 ? setTimeout(hideResult, hold) : null;
  }

  function hideResult() {
    clearTimeout(resTimer);
    resTimer = null;
    el.res.classList.add('hidden');
    el.resRebuild.dataset.armed = '0';
    el.resRebuild.classList.remove('confirm');
    el.resRebuild.textContent = 'Recriar carro';
  }

  // ------------------------------------------------------------ ações

  function applyAll() {
    dropQueue();
    post('apply', { values: S.values, full: true }).then((res) => {
      if (res && res.values) {
        setAll(res.values);
        showResult(res.transmission);
      } else {
        toast('Não foi possível aplicar. Você ainda está no carro?', 'bad');
      }
    });
  }

  function save() {
    dropQueue();
    readFlags();
    post('save', { values: S.values, flags: S.flags });
  }

  // "Ler o carro": o client diz a classe e o nome do modelo; o FULLMEC devolve os valores
  // de referência realista (ficha do carro real quando existe, senão a mediana da classe),
  // já aplicados no carro ao vivo. Daí em diante é revisar e mandar por cima o que quiser.
  function calibrate() {
    if (S.busy) return;
    setBusy(true);
    post('calibrate', {}).then((res) => {
      setBusy(false);
      if (!res || !res.ok || !res.values) {
        toast(res && res.why ? `Não deu para calibrar: ${res.why}` : 'Não consegui calibrar este carro.', 'bad');
        return;
      }
      setAll(res.values);
      post('apply', { values: S.values, full: true }).then((r) => {
        if (r && r.values) { setAll(r.values); showResult(r.transmission); }
        runDiag();
      });
      toast('Carro lido e calibrado dentro do padrão realista da classe dele.', 'ok');
    });
  }

  function resetAll() {
    dropQueue();
    post('reset', {}).then((res) => {
      if (res && res.ok && res.values) {
        setAll(res.values);
        toast('Handling original restaurado.', 'ok');
      } else {
        toast('Não há valores originais guardados.', 'bad');
      }
    });
  }

  function rebuildCar() {
    if (S.busy) return;
    hideResult();
    setBusy(true);
    dropQueue();
    post('rebuild', {}).then((res) => {
      if (!res || !res.ok) { setBusy(false); toast('Agora não dá para recriar o carro.', 'bad'); return; }
      // rede de segurança: se o jogo não responder, libera os botões
      setTimeout(() => { if (S.busy) setBusy(false); }, 20000);
    });
  }

  // FECHAR = SALVAR: o ajuste que está na tela é gravado no servidor sozinho antes de o
  // menu cair (o client guarda o mesmo valor no autosave, este é o caminho da interface).
  // Se você não mexeu em nada, não gravamos nada: nenhum tune inútil.
  function close() {
    dropQueue();
    const fim = () => post('close', {});
    if (S.fields.some((f) => isChanged(f.id))) {
      readFlags();
      post('save', { values: S.values, flags: S.flags }).then(fim, fim);
    } else {
      fim();
    }
  }

  function setSaved(v) {
    S.saved = !!v;
    el.chip.classList.toggle('hidden', !S.saved);
    el.del.classList.toggle('hidden', !S.saved);
  }

  // O carimbo da versão é como você sabe se o FiveM carregou o html novo ou o velho.
  function showVehicle() {
    const nome = S.vehicle.name || '—';
    // quando o nome que o jogo lê é outro, isto aqui é a prova: sem ele o override vai num
    // nome que nenhum carro consulta e a handling "volta ao normal" no restart.
    const dif = S.showHandlingName && S.handling && S.handling !== nome;
    el.veh.textContent = nome
      + (dif ? ` · handling ${S.handling}` : '')
      + (S.version ? ' · v' + S.version : ' · html ANTIGO em cache');
    el.veh.classList.toggle('stale', !S.version);
    el.credit.textContent = S.credit ? ' | ' + S.credit : '';
    el.credit.classList.toggle('hidden', !S.credit);
  }

  function setBusy(on) {
    S.busy = on;
    $('#btnApply').disabled = on;
    $('#btnReset').disabled = on;
    if (el.calibrate) el.calibrate.disabled = on;
    el.rebuild.disabled = on;
    el.resRebuild.disabled = on;
  }

  // ------------------------------------------------------------ eventos da interface

  $('#btnApply').addEventListener('click', applyAll);
  $('#btnSave').addEventListener('click', save);
  el.calibrate.addEventListener('click', calibrate);
  $('#btnReset').addEventListener('click', resetAll);
  $('#btnClose').addEventListener('click', close);
  $('#btnClose2').addEventListener('click', close);

  el.del.addEventListener('click', () => {
    confirmTwice(el.del, 'confirmar apagar?', () => { dropQueue(); post('delete', {}); });
  });

  el.rebuild.addEventListener('click', () => {
    confirmTwice(el.rebuild, 'clicar de novo', () => rebuildCar());
  });

  el.resRebuild.addEventListener('click', () => {
    confirmTwice(el.resRebuild, 'clicar de novo', () => rebuildCar());
  });

  el.mountRebuild.addEventListener('click', () => {
    confirmTwice(el.mountRebuild, 'clicar de novo', () => rebuildCar());
  });

  el.resClose.addEventListener('click', hideResult);
  // um clique na caixa (fora dos botões) já libera a tela antes de esperar a contagem
  el.res.addEventListener('click', (e) => { if (!e.target.closest('button')) hideResult(); });

  $('#btnXml').addEventListener('click', () => {
    const open = el.xmlBox.classList.toggle('hidden') === false;
    if (open) {
      // o XML ocupa a mesma área da lista: sai da aba Acesso antes de abrir
      if (S.group === ACC) {
        S.group = S.groups[0] ? S.groups[0].id : null;
        Object.keys(S.tabs).forEach((k) => S.tabs[k].classList.toggle('on', k === S.group));
        el.app.classList.remove('access-mode');
        el.access.classList.add('hidden');
      }
      writeFlags();
      el.xmlText.value = buildXml();
      el.list.classList.add('hidden');
      el.empty.classList.add('hidden');
      // o XML usa a mesma área da lista E das abas de arquivo: as duas têm que sair da frente
      el.metaBox.classList.add('hidden');
    } else {
      el.list.classList.remove('hidden');
      selectGroup(S.group || (S.groups[0] ? S.groups[0].id : null));
    }
    el.tabsWrap.classList.toggle('hidden', open);
    el.help.classList.toggle('hidden', open);
  });

  $('#btnGen').addEventListener('click', () => { el.xmlText.value = buildXml(); toast('XML gerado com os valores atuais.', 'ok'); });
  $('#btnCopy').addEventListener('click', () => {
    el.xmlText.focus();
    el.xmlText.select();
    let ok = false;
    try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
    toast(ok ? 'XML copiado.' : 'Não consegui copiar. Selecione o texto e use Ctrl+C.', ok ? 'ok' : 'warn');
  });
  $('#btnImport').addEventListener('click', () => importXml(el.xmlText.value));

  // abas vehicles.meta / carcols.meta — nada aqui acontece sem confirmação
  el.metaReload.addEventListener('click', () => {
    const kind = META_KIND[S.group];
    if (!kind) return;
    if (el.metaText.value.trim()) {
      confirmTwice(el.metaReload, 'confirmar recarregar?', () => loadMeta(kind));
      return;
    }
    loadMeta(kind);
  });
  el.metaLock.addEventListener('click', () => {
    if (S.metaUnlocked) { setMetaLock(false); toast('Edição travada de novo.', 'warn'); return; }
    if (S.metaWaiting) { toast('Espere o arquivo carregar antes de liberar a edição.', 'warn'); return; }
    if (!el.metaText.value.trim()) { toast('Não há arquivo aberto para editar.', 'bad'); return; }
    confirmTwice(el.metaLock, 'confirmar liberação?', () => {
      setMetaLock(true);
      toast('Edição liberada. Ainda precisa confirmar no Salvar.', 'warn');
      el.metaText.focus();
    });
  });
  el.metaText.addEventListener('input', syncMetaControls);
  el.metaSaveFile.addEventListener('click', () => {
    const kind = META_KIND[S.group];
    if (!kind || !S.metaUnlocked) { toast('Libere a edição (com confirmação) antes de gravar.', 'bad'); return; }
    if (!el.metaText.value.trim()) { toast('Não há arquivo carregado para gravar.', 'bad'); return; }
    confirmTwice(el.metaSaveFile, 'confirmar gravar?', () => {
      post('metaSave', { kind, text: el.metaText.value });
      setMetaLock(false);
      toast(`Enviando o ${kind}.meta para gravar no arquivo do pack. Para gravar de novo, libere a edição outra vez.`, 'ok');
    });
  });
  el.metaCopy.addEventListener('click', () => {
    el.metaText.focus();
    el.metaText.select();
    let ok = false;
    try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
    toast(ok ? 'Arquivo copiado.' : 'Não consegui copiar. Selecione o texto e use Ctrl+C.', ok ? 'ok' : 'warn');
  });

  // barra de abas: setas nas pontas e roda do mouse rolando na horizontal
  el.tabsPrev.addEventListener('click', () => scrollTabs(-1));
  el.tabsNext.addEventListener('click', () => scrollTabs(1));
  el.tabs.addEventListener('scroll', tabsArrows);
  el.tabs.addEventListener('wheel', (e) => {
    if (el.tabs.scrollWidth <= el.tabs.clientWidth) return;
    e.preventDefault();
    el.tabs.scrollLeft += Math.abs(e.deltaY) >= Math.abs(e.deltaX) ? e.deltaY : e.deltaX;
  }, { passive: false });
  window.addEventListener('resize', () => { tabsArrows(); centerTab(S.group); });

  el.search.addEventListener('input', applyFilter);

  el.accBtn.addEventListener('click', addAccess);
  el.accInput.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') { e.preventDefault(); addAccess(); }
  });

  el.live.addEventListener('change', () => {
    S.live = el.live.checked;
    try { localStorage.setItem('fullmec_live', S.live ? '1' : '0'); } catch (e) { /* sem storage */ }
    toast(S.live ? `Ao vivo ligado: aplica sozinho ${fmtMs(S.applyDelay)} depois de parar de mexer na barra.`
      : 'Ao vivo desligado: use Atualizar handling para aplicar.',
      S.live ? 'ok' : 'warn');
  });

  el.drive.addEventListener('change', () => {
    post('drive', { enabled: el.drive.checked });
    if (el.drive.checked) toast('Modo dirigir: teclado no jogo, mouse no menu. ESC volta a editar.', 'ok');
  });

  el.docs.addEventListener('change', () => {
    el.app.classList.toggle('docs', el.docs.checked);
    try { localStorage.setItem('fullmec_docs', el.docs.checked ? '1' : '0'); } catch (e) { /* sem storage */ }
  });

  el.onlyChanged.addEventListener('change', () => {
    applyFilter();
    if (el.onlyChanged.checked) toast('Mostrando só o que você já mexeu, de todas as abas.', 'ok');
  });

  el.hints.addEventListener('change', () => {
    S.hintsOn = el.hints.checked;
    try { localStorage.setItem('fullmec_hints', S.hintsOn ? '1' : '0'); } catch (e) { /* sem storage */ }
    el.app.classList.toggle('hints', S.hintsOn && !!S.hints);
    Object.keys(S.rows).forEach(refreshRow);
    toast(S.hintsOn
      ? 'Dicas ligadas: faixa dourada = onde os carros REAIS desta classe ficam; tracejado = a sugestão do carro real (realistic.lua). Nada muda no carro.'
      : 'Dicas desligadas: as barras voltaram limpas.',
      'ok');
  });

  function setGlass(pct) {
    // piso de 50%: abaixo disso o painel fica ilegível em cima do jogo
    pct = Math.min(100, Math.max(50, Number(pct) || 82));
    el.opac.value = pct;
    document.documentElement.style.setProperty('--alpha', String(pct / 100));
    try { localStorage.setItem('fullmec_glass', String(pct)); } catch (e) { /* sem storage */ }
  }
  el.opac.addEventListener('input', () => setGlass(Number(el.opac.value)));

  el.logToggle.addEventListener('click', () => {
    const fechado = el.log.classList.toggle('folded');
    el.logToggle.textContent = fechado ? 'mostrar' : 'ocultar';
  });

  el.help.addEventListener('toggle', () => {
    try { localStorage.setItem('fullmec_help', el.help.open ? '1' : '0'); } catch (e) { /* sem storage */ }
  });

  [el.fModel, el.fHandling, el.fDamage, el.fAi, el.fAdv].forEach((i) => i.addEventListener('change', readFlags));

  document.addEventListener('keydown', (e) => {
    if (el.app.classList.contains('hidden')) return;
    // com o resumo aberto, o primeiro ESC fecha só o resumo
    if (e.key === 'Escape' && !el.res.classList.contains('hidden')) { e.preventDefault(); hideResult(); return; }
    if (e.key === 'Escape') { e.preventDefault(); close(); return; }
    // na aba Acesso o Enter é do campo de adicionar, não do carro
    if (S.group === ACC && e.key === 'Enter') return;
    // Enter fora de um campo de texto = atualizar handling (com o slider focado também)
    const a = document.activeElement;
    const digitando = a && (a.tagName === 'TEXTAREA' || (a.tagName === 'INPUT' && a.type !== 'range'));
    if (e.key === 'Enter' && !digitando) {
      e.preventDefault();
      applyAll();
    }
  });

  // ------------------------------------------------------------ mensagens do jogo

  function open(d) {
    S.canManage = d.canManage === true;
    S.access = Array.isArray(d.access) ? d.access : [];
    S.rank = Number.isFinite(Number(d.rank)) ? Number(d.rank) : null;
    S.rankLabel = d.rankLabel ? String(d.rankLabel) : '';
    el.rank.textContent = S.rank === null ? '' : `${S.rankLabel || ('nível ' + S.rank)} · nv${S.rank}`;
    el.rank.title = S.rank === null ? 'seu nível de staff no FULLMEC'
      : `Nível ${S.rank} (${S.rankLabel || 'sem nome'}). Gerência: ${S.canManage ? 'sim' : 'não'}.`;
    el.rank.classList.toggle('hidden', S.rank === null);
    showManageTabs(S.canManage);

    if (!S.built) {
      S.fields = d.fields || [];
      S.groups = d.groups || [];
      S.byId = {};
      S.fields.forEach((f) => { S.byId[f.id] = f; });
      build();
    }

    S.rebuild = new Set(d.needsRebuild || []);
    rebuiltAt = null;
    if (d.massNative !== undefined) S.massNative = !!d.massNative;
    S.allowRebuild = d.allowRebuild !== false;
    S.applyDelay = Math.max(0, Number(d.applyDelayMs) || 0);
    if (el.liveSw) el.liveSw.title = S.applyDelay === 0
      ? 'Aplica no próximo frame do jogo, sem espera nenhuma. Desligue para usar só o botão Atualizar.'
      : `Aplica no carro ${fmtMs(S.applyDelay)} depois de você parar de mexer na barra. Desligue para usar só o botão Atualizar.`;
    S.resultHold = d.resultHoldMs === undefined ? 5000 : Math.max(0, Number(d.resultHoldMs) || 0);
    S.vehicle = d.vehicle || S.vehicle;
    if (d.version) S.version = d.version;
    if (d.credit !== undefined) S.credit = String(d.credit).trim();
    if (d.decor !== undefined) el.app.classList.toggle('no-decor', !d.decor);
    S.orig = d.originals || {};
    S.values = Object.assign({}, d.values || {});
    S.flags = Object.assign(S.flags, d.flags || {});
    S.sub = d.sub === 'CBikeHandlingData' ? 'CBikeHandlingData' : 'CCarHandlingData';
    S.handling = d.handling || '';
    S.handlingWhy = d.handlingWhy || '';
    S.showHandlingName = d.showHandlingName !== false;
    if (Array.isArray(d.subDefaults)) S.subDefaults = d.subDefaults;
    showMotoTab(S.sub === 'CBikeHandlingData');

    // dica de classe: só os números deste veículo, nada aqui limita o arrastar
    S.hints = d.hints && typeof d.hints === 'object' ? d.hints : null;
    // tuning LSCustoms instalado no carro (leitura do client) + os fatores que o alvo realista
    // recebe por causa dele: com FULL TUNING, "ideal" passa a ser o ideal do carro tunado
    S.tune = d.tune && typeof d.tune === 'object' ? d.tune : null;
    S.tuneF = d.tuneF && typeof d.tuneF === 'object' ? d.tuneF : null;
    updateTuneChip();
    // sugestão do carro REAL: junto da dica de classe, no mesmo liga/desliga
    S.sug = d.sug && typeof d.sug === 'object' ? d.sug : null;
    if (d.showSug === false) S.sug = null;
    let hintPref = null;
    try { hintPref = localStorage.getItem('fullmec_hints'); } catch (e) { /* sem storage */ }
    if (hintPref === null) S.hintsOn = d.showHints !== false;
    else S.hintsOn = hintPref === '1';
    if (el.hints) el.hints.checked = S.hintsOn;
    el.app.classList.toggle('hints', S.hintsOn && !!S.hints);
    if (el.helpHints) {
      el.helpHints.innerHTML = S.hints
        ? `Este veículo é de classe <b>${hintClass()}</b>: ${Number(S.hints.campos) || 0} ajustes têm faixa de dica, `
          + 'medida nos handling.meta dos carros reais deste servidor.'
        : 'Este veículo é de uma classe sem números medidos no servidor, então nenhuma faixa de dica aparece — '
          + 'as barras continuam funcionando igual.';
      el.helpHints.classList.remove('hidden');
    }

    showVehicle();
    S.mount = d.mounted && typeof d.mounted === 'object' ? d.mounted : null;
    showMount();
    el.hname.value = S.handling || S.vehicle.name || '';
    el.hname.title = S.handling && S.handling !== (S.vehicle.name || '')
      ? `O jogo lê a handling pelo nome acima (veículos.meta: <handlingId>). No painel o carro aparece como ${S.vehicle.name}. ${S.handlingWhy}`
      : 'Nome do <handlingName> usado no XML';
    writeFlags();
    setSaved(d.saved);
    el.rebuild.style.display = d.allowRebuild === false ? 'none' : '';

    el.drive.checked = false;
    el.onlyChanged.checked = false;
    el.search.value = '';
    el.accInput.value = '';
    el.xmlBox.classList.add('hidden');
    el.metaBox.classList.add('hidden');
    el.metaText.value = '';
    S.metaWaiting = null;
    setMetaLock(false);
    el.list.classList.remove('hidden');
    el.tabsWrap.classList.remove('hidden');
    el.help.classList.remove('hidden');
    el.app.classList.remove('access-mode');
    el.access.classList.add('hidden');
    hideResult();
    setAccBusy(false);

    if (!S.canManage && S.group === ACC) S.group = S.groups[0] ? S.groups[0].id : null;
    if (META_KIND[S.group]) S.group = S.groups[0] ? S.groups[0].id : null;

    Object.keys(S.rows).forEach(refreshRow);
    refreshSummary();
    selectGroup(S.group || (S.groups[0] ? S.groups[0].id : ACC));

    el.app.classList.remove('hidden');
    // o menu acabou de aparecer: ainda não tem largura medida, então a barra centraliza na próxima passada
    requestAnimationFrame(() => { centerTab(S.group); tabsArrows(); });
  }

  window.addEventListener('message', (e) => {
    const d = e.data;
    if (!d || !d.action) return;
    switch (d.action) {
      case 'open': open(d); break;
      case 'close':
        dropQueue();
        S.busy = false;
        setBusy(false);
        el.app.classList.add('hidden');
        break;
      case 'toast': toast(d.text, d.kind); break;
      case 'saved': setSaved(d.value); break;
      case 'values':
        // o tune foi apagado no servidor: volta os sliders ao original do carro
        if (d.originals) S.orig = d.originals;
        if (d.values) setAll(d.values);
        break;
      case 'metaData': {
        const want = S.metaWaiting;
        if (!want || d.kind !== want) break;
        S.metaWaiting = null;
        if (d.ok) {
          el.metaText.value = d.text || '';
          el.metaInfo.textContent = d.info || 'Arquivo aberto.';
        } else {
          el.metaText.value = '';
          el.metaInfo.textContent = d.info || 'Não consegui abrir o arquivo.';
        }
        syncMetaControls();
        break;
      }
      case 'access':
        if (Array.isArray(d.list)) { S.access = d.list; renderAccess(); }
        setAccBusy(false);
        if (d.kind === 'ok') el.accInput.value = '';
        if (d.text) toast(d.text, d.kind);
        break;
      case 'driveOff':
        el.drive.checked = false;
        toast('De volta ao modo edição.', 'ok');
        break;
      case 'rebuildDone':
        setBusy(false);
        if (!d.ok) { toast('Não consegui recriar o carro.', 'bad'); break; }
        S.vehicle = d.vehicle || S.vehicle;
        if (d.originals) S.orig = d.originals;
        if (d.mounted) S.mount = d.mounted;
        showVehicle();
        showMount();
        if (d.values) setAll(d.values);
        // o câmbio agora foi montado com estes valores: só volta a pedir "recria" se mexer neles
        rebuiltAt = Object.assign({}, S.values);
        Object.keys(S.rows).forEach(refreshRow);
        refreshSummary();
        toast('Carro recriado: câmbio recalculado com os valores novos.', 'ok');
        break;
      default: break;
    }
  });

  // preferências guardadas (vidro, explicações, ao vivo e caixa "Como usar")
  try {
    const g = parseInt(localStorage.getItem('fullmec_glass'), 10);
    if (g >= 50 && g <= 100) setGlass(g); else setGlass(76);
    if (localStorage.getItem('fullmec_help') === '1') el.help.open = true;
    if (localStorage.getItem('fullmec_docs') === '1') { el.docs.checked = true; el.app.classList.add('docs'); }
    if (localStorage.getItem('fullmec_live') === '0') { el.live.checked = false; S.live = false; }
  } catch (e) { setGlass(76); }
})();
