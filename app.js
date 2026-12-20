/* Loot Trail guides: find a guide, or make one and get its Loot Trail code.
   Plain browser JavaScript, no build step. Everything runs on the page. */
(function () {
  'use strict';

  var REPO = 'jemxas/Gear-Trail';
  var CLASSES = {
    Warrior: ['Arms', 'Fury', 'Protection'], Paladin: ['Holy', 'Protection', 'Retribution'],
    Hunter: ['Beast Mastery', 'Marksmanship', 'Survival'], Rogue: ['Assassination', 'Combat', 'Subtlety'],
    Priest: ['Discipline', 'Holy', 'Shadow'], Shaman: ['Elemental', 'Enhancement', 'Restoration'],
    Mage: ['Arcane', 'Fire', 'Frost'], Warlock: ['Affliction', 'Demonology', 'Destruction'],
    Druid: ['Balance', 'Feral', 'Restoration']
  };
  var FAC = { A: 'Alliance', H: 'Horde', B: 'Both' };
  // Armor each class should get in a guide (Loot Trail's own rule): main type, and from 40 the next one up.
  var MAIN_ARMOR = { Warrior: [3, 4], Paladin: [3, 4], Hunter: [2, 3], Shaman: [2, 3], Rogue: [2], Druid: [2], Priest: [1], Mage: [1], Warlock: [1] };
  var ARMOR_NAME = { 1: 'cloth', 2: 'leather', 3: 'mail', 4: 'plate' };
  var ARMOR_TEXT = {
    Warrior: 'mail until 40, then plate', Paladin: 'mail until 40, then plate', Hunter: 'leather until 40, then mail',
    Shaman: 'leather until 40, then mail', Rogue: 'leather', Druid: 'leather', Priest: 'cloth', Mage: 'cloth', Warlock: 'cloth'
  };
  // Weapon types each class can use (item subclass numbers).
  var WEAPONS = {
    Warrior: [0, 1, 4, 5, 7, 8, 6, 10, 13, 15, 2, 3, 18, 16], Paladin: [0, 1, 4, 5, 7, 8, 6],
    Hunter: [0, 1, 7, 8, 6, 10, 13, 15, 2, 3, 18, 16], Rogue: [15, 13, 4, 7, 2, 3, 18, 16],
    Priest: [4, 10, 15, 19], Shaman: [0, 1, 4, 5, 10, 13, 15], Mage: [7, 10, 15, 19], Warlock: [7, 10, 15, 19],
    Druid: [4, 5, 10, 13, 15]
  };
  var BODY = ['Head', 'Shoulder', 'Chest', 'Wrist', 'Hands', 'Waist', 'Legs', 'Feet'];
  var SLOTS = ['Head', 'Neck', 'Shoulder', 'Back', 'Chest', 'Wrist', 'Hands', 'Waist', 'Legs', 'Feet',
    'Finger 1', 'Finger 2', 'Trinket 1', 'Trinket 2', 'Main Hand', 'Off Hand', 'Ranged'];
  var BRACKETS = [['lvl', 'Leveling', 10], ['20', 'Level 20', 20], ['30', 'Level 30', 30], ['40', 'Level 40', 40],
    ['50', 'Level 50', 50], ['bis', 'Pre-raid best in slot', 55]];
  var SOURCES = ['Quest', 'Dungeon', 'Crafted', 'Vendor', 'Other'];
  var CRAFTS = ['blacksmithing', 'tailoring', 'leatherworking', 'engineering', 'jewelcrafting', 'alchemy', 'enchanting', 'crafted'];
  // Text sections, in the guide template's order: [key, label, step, hint, rows].
  var TEXT = [
    ['summary', 'Role, talents and playstyle', 'overview', 'One or two lines under the guide name.', 2],
    ['tips', 'Leveling tips', 'tips', 'What a new character needs, from level 1 until leaving the starting zones.', 6],
    ['stats', 'Stat priority', 'gear', 'Example: Stamina > Strength > Armor > Defense', 2],
    ['consumables', 'Consumables and enchants', 'gear', 'Flasks, elixirs, food and enchants.', 4],
    ['specs', 'Specializations', 'combat', 'What each spec is good for.', 3],
    ['talents', 'Leveling talents', 'combat', 'Point order from 10 to 60.', 6],
    ['endgame', 'Endgame build', 'combat', 'The build at 60 and its key talents.', 4],
    ['rotation', 'Rotation: solo', 'combat', 'Pulls and abilities, in order.', 4],
    ['dungeons', 'Rotation: dungeons', 'combat', 'Group or tanking order.', 4],
    ['prof', 'Professions', 'prof', 'Which two to take, and why.', 4],
    ['profLook', 'What to look out for', 'prof', 'Recipes, materials or camp features worth knowing.', 3],
    ['addons', 'Add-ons', 'misc', 'Add-ons the guide recommends.', 3],
    ['notes', 'Notes', 'misc', 'Anything else players should know.', 3],
    ['sources', 'Sources', 'misc', 'Links the guide is based on.', 3]
  ];
  var STEPS = [['overview', 'Overview'], ['tips', 'Leveling tips'], ['gear', 'Gear'], ['combat', 'Combat'],
    ['prof', 'Professions'], ['misc', 'Misc'], ['check', 'Check and copy'], ['submit', 'Submit your guide']];
  var STEP_INFO = {
    tips: 'The template\'s Leveling tips section.',
    combat: 'The template\'s Combat section: specializations, leveling talents, endgame build and rotation.',
    prof: 'The template\'s Professions section.',
    misc: 'The template\'s Misc section: add-ons, notes and sources.'
  };

  // ---------------------------------------------------------------- state
  var DRAFT_KEY = 'geartrail-draft-v1';
  function blankDraft() {
    return { cls: 'Paladin', spec: 'Protection', faction: 'A', author: '', text: {}, gear: {}, imported: 0, codeQuests: {}, codeDrops: {} };
  }
  var S = {
    page: 'find', mode: 'import', step: 'overview', bracket: '20', pasted: '', kind: 'new', note: '',
    find: { cls: 'Paladin', spec: 'Protection', faction: 'A' }, focus: '',
    draft: load() || blankDraft()
  };
  var DATA = { items: null, quests: null, guides: null, guideFiles: {} };

  function load() { try { var t = localStorage.getItem(DRAFT_KEY); return t ? JSON.parse(t) : null; } catch (e) { return null; } }
  function save() { try { localStorage.setItem(DRAFT_KEY, JSON.stringify(S.draft)); } catch (e) { /* private window */ } }

  function fetchJSON(path) {
    return fetch(path, { cache: 'no-cache' }).then(function (r) { if (!r.ok) throw new Error(path + ' ' + r.status); return r.json(); });
  }
  function loadLookups() {
    if (DATA.items && DATA.quests) return Promise.resolve();
    return Promise.all([fetchJSON('data/items.json'), fetchJSON('data/quests.json')]).then(function (r) {
      DATA.items = r[0]; DATA.quests = r[1];
    }).catch(function () { DATA.items = DATA.items || {}; DATA.quests = DATA.quests || {}; });
  }
  function loadGuides() {
    if (DATA.guides) return Promise.resolve(DATA.guides);
    return fetchJSON('guides/index.json').then(function (g) { DATA.guides = g; return g; })
      .catch(function () { DATA.guides = []; return []; });
  }
  function loadGuide(slug) {
    if (DATA.guideFiles[slug]) return Promise.resolve(DATA.guideFiles[slug]);
    return fetchJSON('guides/' + encodeURIComponent(slug) + '.json').then(function (g) { DATA.guideFiles[slug] = g; return g; });
  }

  // ---------------------------------------------------------------- helpers
  function esc(t) {
    return String(t == null ? '' : t).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  function el(id) { return document.getElementById(id); }
  function title(d) { return d.cls + ' — ' + d.spec + ' (' + FAC[d.faction] + ')'; }
  function codeTitle(d) { return d.cls + ' - ' + d.spec + ' (' + FAC[d.faction] + ')'; }
  function slugOf(d, by) { return (d.cls + '-' + d.spec + '-' + FAC[d.faction] + '-' + (by || 'guide')).toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, ''); }
  function toast(msg) {
    var t = document.createElement('div'); t.className = 'toast'; t.textContent = msg; document.body.appendChild(t);
    setTimeout(function () { t.remove(); }, 1800);
  }
  function copy(text, msg) {
    function done() { toast(msg || 'Copied'); }
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(done, function () { fallbackCopy(text); done(); });
    } else { fallbackCopy(text); done(); }
  }
  function fallbackCopy(text) {
    var a = document.createElement('textarea'); a.value = text; a.style.position = 'fixed'; a.style.opacity = '0';
    document.body.appendChild(a); a.select(); try { document.execCommand('copy'); } catch (e) { /* ignore */ } a.remove();
  }
  function opts(list, cur) {
    return list.map(function (o) {
      var v = Array.isArray(o) ? o[0] : o, l = Array.isArray(o) ? o[1] : o;
      return '<option value="' + esc(v) + '"' + (String(v) === String(cur) ? ' selected' : '') + '>' + esc(l) + '</option>';
    }).join('');
  }
  function bracketName(b) { for (var i = 0; i < BRACKETS.length; i++) if (BRACKETS[i][0] === b) return BRACKETS[i][1]; return b; }
  function bracketLevel(b) { for (var i = 0; i < BRACKETS.length; i++) if (BRACKETS[i][0] === b) return BRACKETS[i][2]; return 1; }
  function clean(t) { return String(t || '').replace(/[\^~]/g, '-').replace(/\|/g, '/').replace(/\r?\n/g, ' // ').replace(/\s+/g, ' ').trim(); }

  // ---------------------------------------------------------------- lookups
  // Finds an item every way it can, in this order:
  // 1. an item ID or Wowhead link written with it ("item=12345", "/item/12345", "#12345", a bare number),
  // 2. its exact name, 3. its name tidied up (quotes, dashes, brackets, "the", extra spaces),
  // 4. one close match (a small typo), only when exactly one name is that close.
  function normName(s) {
    return String(s || '').toLowerCase()
      .replace(/[\u2018\u2019\u02bc`´]/g, "'").replace(/[\u201c\u201d]/g, '"').replace(/[\u2013\u2014]/g, '-')
      .replace(/\[|\]/g, '').replace(/\s*\((heroic|normal|bop|boe|quest|drop|rare|epic)\)\s*$/i, '')
      .replace(/^(the|a|an)\s+/, '').replace(/[^a-z0-9' -]/g, ' ').replace(/\s+/g, ' ').trim();
  }
  var NORM = null, QNORM = null;
  function normIndex() {
    if (NORM || !DATA.items) return NORM;
    NORM = {};
    Object.keys(DATA.items).forEach(function (k) { var n = normName(k); if (!(n in NORM)) NORM[n] = k; });
    return NORM;
  }
  function editDist(a, b, max) {
    if (Math.abs(a.length - b.length) > max) return max + 1;
    var prev = [], cur, i, j;
    for (j = 0; j <= b.length; j++) prev[j] = j;
    for (i = 1; i <= a.length; i++) {
      cur = [i]; var best = i;
      for (j = 1; j <= b.length; j++) {
        cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
        if (cur[j] < best) best = cur[j];
      }
      if (best > max) return max + 1;
      prev = cur;
    }
    return prev[b.length];
  }
  function itemInfo(name) {
    if (!name) return null;
    var raw = String(name).trim();
    var idm = /item[=\/](\d+)/i.exec(raw) || /#(\d{2,})\b/.exec(raw) || /^(\d+)$/.exec(raw);
    var asRow = function (k, how) { var r = DATA.items[k]; return r ? { id: r[0], cl: r[1], sub: r[2], how: how } : null; };
    var nameOnly = raw.replace(/\[([^\]]*)\]\([^)]*\)/g, '$1').replace(/https?:\/\/\S+/g, '').replace(/#\d+/g, '').trim();
    if (DATA.items) {
      var exact = asRow(nameOnly.toLowerCase(), 'name');
      if (idm) return { id: +idm[1], cl: exact ? exact.cl : 0, sub: exact ? exact.sub : 0, how: 'link' };
      if (exact) return exact;
      var idx = normIndex(), n = normName(nameOnly);
      if (n && idx[n]) return asRow(idx[n], 'tidied');
      // One close match only: a typo of a letter or two in a longer name.
      if (n.length >= 8) {
        var hit = null, count = 0, max = n.length >= 16 ? 2 : 1;
        Object.keys(idx).forEach(function (k) {
          if (count > 1 || Math.abs(k.length - n.length) > max) return;
          if (editDist(n, k, max) <= max) { hit = k; count++; }
        });
        if (count === 1) { var r = asRow(idx[hit], 'close'); if (r) { r.close = idx[hit]; return r; } }
      }
    } else if (idm) return { id: +idm[1], cl: 0, sub: 0, how: 'link' };
    return null;
  }
  // An item ID from a Wowhead link (item=12345 or /item/12345) or a plain number.
  function itemIdFrom(v) {
    var w = String(v || '').trim();
    var m = /item[=\/](\d+)/i.exec(w) || /^(\d+)$/.exec(w);
    return m ? +m[1] : 0;
  }
  // A quest from a Wowhead link, a number, or its name (a zone in brackets after it is fine).
  function questInfo(where, faction) {
    var w = String(where || '').trim();
    var m = /quest[=\/](\d+)/i.exec(w) || /^(\d+)$/.exec(w);
    if (m) return { id: +m[1], level: 0, name: '', zone: '' };
    var zone = '', nm = w;
    var z = /^(.*?)\s*\(([^)]*)\)\s*$/.exec(w);
    if (z) { nm = z[1]; zone = z[2]; }
    if (!DATA.quests) return null;
    var list = DATA.quests[nm.toLowerCase()];
    if (!list) {
      // Tidied name (quotes, dashes, "Quest:" in front), then a single close match for a small typo.
      if (!QNORM) { QNORM = {}; Object.keys(DATA.quests).forEach(function (k) { var n0 = normName(k); if (!(n0 in QNORM)) QNORM[n0] = k; }); }
      var n = normName(nm.replace(/^quest:?\s*/i, ''));
      if (QNORM[n]) list = DATA.quests[QNORM[n]];
      else if (n.length >= 8) {
        var hit = null, count = 0, max = n.length >= 16 ? 2 : 1;
        Object.keys(QNORM).forEach(function (k) {
          if (count > 1 || Math.abs(k.length - n.length) > max) return;
          if (editDist(n, k, max) <= max) { hit = k; count++; }
        });
        if (count === 1) list = DATA.quests[QNORM[hit]];
      }
    }
    if (!list) return null;
    // Chains often share one name: take the last step (highest level, then newest ID).
    var mine = list.filter(function (q) { return q[2] === 'B' || q[2] === faction; });
    if (!mine.length) mine = list;
    var pick = mine.slice().sort(function (a, b) { return (b[1] - a[1]) || (b[0] - a[0]); })[0];
    return { id: pick[0], level: pick[1], name: nm, zone: zone };
  }
  function dungeonLevel(row, b) {
    var m = /(\d+)/.exec(row.dlevel || row.levels || '');
    return m ? +m[1] : bracketLevel(b);
  }

  // Everything the codes and checks need, worked out from the draft.
  function resolve(d) {
    var rows = [];
    BRACKETS.forEach(function (bk) {
      var g = d.gear[bk[0]] || {};
      SLOTS.forEach(function (slot) {
        var r = g[slot]; if (!r || !String(r.item || '').trim()) return;
        var item = String(r.item).trim(), key = item.toLowerCase();
        var info = itemInfo(item);
        var out = { b: bk[0], slot: slot, r: r, item: item, info: info, qid: 0, q: null, itemID: 0 };
        if (r.src === 'Quest') {
          var q = questInfo(r.where, d.faction);
          out.q = q;
          // A Wowhead link wins, then the guide's own code, then the quest's name.
          var linked = /quest[=\/]\d+|^\d+$/i.test(String(r.where || '').trim());
          out.qid = (linked && q && q.id) || (d.codeQuests || {})[key] || (q && q.id) || 0;
        } else if (r.src === 'Dungeon') {
          // An ID or Wowhead link typed for this item wins, then the guide's own code, then the name.
          out.itemID = itemIdFrom(r.id) || (d.codeDrops || {})[key] || (info && info.id) || 0;
        } else {
          out.itemID = itemIdFrom(r.id) || (info && info.id) || 0;
        }
        rows.push(out);
      });
    });
    return rows;
  }

  function buildGT1(d, rows) {
    var parts = ['GT1^' + clean(codeTitle(d)) + '^' + (d.faction === 'B' ? 'B' : d.faction)];
    var seenQ = {}, seenD = {};
    rows.forEach(function (x) {
      if (x.r.src === 'Quest' && x.qid && !seenQ[x.qid]) {
        seenQ[x.qid] = 1;
        var lvl = (x.q && x.q.level) || bracketLevel(x.b);
        parts.push([x.qid, lvl, clean(x.item), clean(x.q ? x.q.zone : ''), clean(x.q ? x.q.name : ''), ''].join('^'));
      } else if (x.r.src === 'Dungeon' && !seenD[x.item.toLowerCase()]) {
        seenD[x.item.toLowerCase()] = 1;
        parts.push(['D' + (x.itemID || 0), dungeonLevel(x.r, x.b), clean(x.item), clean(x.r.where), clean(x.r.boss)].join('^'));
      }
    });
    return parts.join('~');
  }
  function buildGT2(d, rows) {
    var today = new Date().toISOString().slice(0, 10);
    var parts = ['GT2^' + clean(codeTitle(d)) + '^' + d.faction + '^' + clean(d.author || 'Unknown') + '^' + today];
    TEXT.forEach(function (t) { var v = d.text[t[0]]; if (v && v.trim()) parts.push('#' + t[0] + '^' + clean(v)); });
    rows.forEach(function (x) {
      var lvl = x.r.src === 'Quest' ? ((x.q && x.q.level) || bracketLevel(x.b)) : x.r.src === 'Dungeon' ? dungeonLevel(x.r, x.b) : bracketLevel(x.b);
      parts.push(['G', x.b, x.slot, clean(x.item), x.r.src || '', clean(x.r.where), clean(x.r.boss), x.qid || '', x.itemID || '', lvl].join('^'));
    });
    return parts.join('~');
  }

  function checks(d, rows) {
    var out = [];
    if (!d.author.trim()) out.push(['warn', 'Add your name under "Made by" in the Overview.']);
    if (!rows.length) out.push(['warn', 'There is no gear yet. Fill in the gear tables, or import a Claude guide.']);
    var main = MAIN_ARMOR[d.cls] || [], weapons = WEAPONS[d.cls] || [];
    rows.forEach(function (x) {
      var where = bracketName(x.b) + ', ' + x.slot + ': ' + x.item;
      if (x.r.src === 'Quest' && !x.qid) out.push(['warn', where + ' is a quest reward, but its quest wasn\'t found. Paste the Wowhead quest link.']);
      if (x.info && x.info.close && !itemIdFrom(x.r.id)) out.push(['info', where + ' wasn\'t an exact name, so it was matched to "' + x.info.close + '". Check that\'s the right item.']);
      if (x.r.src === 'Dungeon' && !x.itemID) out.push(['warn', where + ' wasn\'t found in the item list. Check the spelling, or paste its Wowhead link or item ID in the box next to it.']);
      if (x.r.src === 'Dungeon' && !String(x.r.where || '').trim()) out.push(['warn', where + ' needs its dungeon.']);
      if (x.info && x.info.cl === 4 && BODY.indexOf(x.slot) >= 0 && x.info.sub >= 1 && x.info.sub <= 4) {
        var lvl = bracketLevel(x.b), ok = [main[0]];
        if (main.length > 1 && lvl >= 40) ok.push(main[1]);
        if (ok.indexOf(x.info.sub) < 0) out.push(['warn', where + ' is ' + ARMOR_NAME[x.info.sub] + '. A ' + d.cls + ' guide should only list ' + ARMOR_TEXT[d.cls] + '.']);
      }
      if (x.info && x.info.cl === 2 && weapons.indexOf(x.info.sub) < 0) out.push(['warn', where + ' is a weapon a ' + d.cls + ' can\'t use.']);
    });
    BRACKETS.forEach(function (bk) {
      if (bk[0] === 'lvl') return;
      var n = rows.filter(function (x) { return x.b === bk[0]; }).length;
      if (!n) out.push(['info', bk[1] + ' has no gear yet.']);
    });
    TEXT.forEach(function (t) { if (!(d.text[t[0]] || '').trim()) out.push(['info', t[1] + ' is empty. Fine if the guide skips it.']); });
    if (d.imported) out.unshift(['ok', 'Imported from a Claude guide: ' + d.imported + ' template sections found.']);
    out.unshift(['ok', 'Guide name: ' + title(d) + '.']);
    return out;
  }

  // ---------------------------------------------------------------- import
  var HEADS = [
    [/^leveling tips\b/, 'tips'], [/^gear$/, 'gear-intro'], [/^stat priority\b/, 'stats', true], [/^armor and weapon rule\b/, 'skip', true],
    [/^leveling gear\b/, 'g:lvl'], [/^mid-level gear\b/, 'skip'], [/^level 20$/, 'g:20'], [/^level 30$/, 'g:30'], [/^level 40$/, 'g:40'],
    [/^level 50$/, 'g:50'], [/^quest rewards\b/, 'questlist'], [/^pre-raid\b/, 'g:bis'], [/^consumables\b/, 'consumables'],
    [/^combat$/, 'skip'], [/^specializations\b/, 'specs'], [/^leveling talents\b/, 'talents'], [/^endgame build\b/, 'endgame'],
    [/^rotation$/, 'rotation'], [/^professions$/, 'prof'], [/^what to look\b/, 'profLook'], [/^misc$/, 'skip'],
    [/^add-ons$/, 'addons'], [/^notes$/, 'notes'], [/^sources$/, 'sources']
  ];
  var SECTION_NAMES = { tips: 'Leveling tips', stats: 'Stat priority', 'g:lvl': 'Leveling gear', 'g:20': 'Level 20', 'g:30': 'Level 30',
    'g:40': 'Level 40', 'g:50': 'Level 50', questlist: 'Quest rewards checklist', 'g:bis': 'Pre-raid best in slot',
    consumables: 'Consumables and enchants', specs: 'Specializations', talents: 'Leveling talents', endgame: 'Endgame build',
    rotation: 'Rotation', prof: 'Professions', addons: 'Add-ons', notes: 'Notes', sources: 'Sources', code: 'Loot Trail code' };
  var HEADER_CELLS = ['slot', 'levels', 'level', 'type', 'spec', 'talent', 'profession', 'add-on'];

  function plain(line) {
    if (/^\s*```/.test(line)) return '';
    return line.replace(/^\s*#{1,6}\s*/, '').replace(/\*\*|__/g, '').replace(/^\s*[-*]\s+\[[ xX]\]\s*/, '').replace(/^\s*[-*]\s+/, '')
      .replace(/^\*(.*)\*$/, '$1').replace(/^_(.*)_$/, '$1').trim();
  }
  function cells(line) {
    var t = line.trim(), c;
    if (t.indexOf('|') >= 0) c = t.replace(/^\|/, '').replace(/\|$/, '').split('|');
    else if (t.indexOf('\t') >= 0) c = t.split('\t');
    else return null;
    c = c.map(function (x) { return x.replace(/\*\*/g, '').trim(); });
    if (c.every(function (x) { return /^:?-{2,}:?$/.test(x) || x === ''; })) return [];
    return c;
  }
  function slotName(raw, taken) {
    var s = String(raw || '').trim().toLowerCase();
    var map = { shoulders: 'Shoulder', shoulder: 'Shoulder', head: 'Head', neck: 'Neck', back: 'Back', cloak: 'Back', chest: 'Chest',
      wrist: 'Wrist', wrists: 'Wrist', hands: 'Hands', hand: 'Hands', waist: 'Waist', legs: 'Legs', feet: 'Feet',
      'main hand': 'Main Hand', 'main-hand': 'Main Hand', 'two-hand': 'Main Hand', 'two hand': 'Main Hand', weapon: 'Main Hand',
      'off hand': 'Off Hand', 'off-hand': 'Off Hand', shield: 'Off Hand', ranged: 'Ranged', relic: 'Ranged', wand: 'Ranged', libram: 'Ranged', idol: 'Ranged', totem: 'Ranged' };
    if (/^(finger|ring)/.test(s)) return taken['Finger 1'] ? 'Finger 2' : 'Finger 1';
    if (/^trinket/.test(s)) return taken['Trinket 1'] ? 'Trinket 2' : 'Trinket 1';
    return map[s] || null;
  }
  function gearRow(c, lvl) {
    // Leveling gear: Levels | Slot | Item | Where to get it | AH price
    // Level tables: Slot | Item | Where to get it | Boss / source | Drop chance | Dungeon level | AH price
    var levels = '', slot, item, where, boss = '', dlevel = '';
    if (lvl) { levels = c[0]; slot = c[1]; item = c[2]; where = c[3] || ''; }
    else { slot = c[0]; item = c[1]; where = c[2] || ''; boss = c[3] || ''; dlevel = c[5] || ''; }
    if (!item || /^(—|-|no clear pick|none)$/i.test(item)) return null;
    // Wowhead links: keep the name to show, and the item / quest ID to find it by.
    var itemId = 0, questId = 0;
    var lm = /\[([^\]]+)\]\(([^)]*)\)/.exec(item);
    if (lm) { var im = /item[=\/](\d+)/i.exec(lm[2]); if (im) itemId = +im[1]; item = lm[1]; }
    else { var bare = /item[=\/](\d+)/i.exec(item); if (bare) { itemId = +bare[1]; item = item.replace(/https?:\/\/\S+/g, '').trim(); } }
    var unlink = function (v) {
      return String(v || '').replace(/\[([^\]]+)\]\(([^)]*)\)/g, function (_, t, u) {
        var qm = /quest[=\/](\d+)/i.exec(u); if (qm && !questId) questId = +qm[1];
        var im2 = /item[=\/](\d+)/i.exec(u); if (im2 && !itemId) itemId = +im2[1];
        return t;
      });
    };
    where = unlink(where); boss = unlink(boss);
    var w = where.trim(), lw = w.toLowerCase(), src, outWhere = w, outBoss = boss;
    if (lvl) {
      var m = /^(.*?),\s*(.*?)(\s*\(.*\))?$/.exec(w);
      if (/^quest\b/i.test(w)) { src = 'Quest'; outWhere = w.replace(/^quest:?\s*/i, ''); }
      else if (m && m[2]) { src = 'Dungeon'; outWhere = m[1]; outBoss = m[2]; }
      else src = 'Other';
    } else if (lw === 'quest') { src = 'Quest'; outWhere = boss; outBoss = ''; }
    else if (lw === 'vendor') { src = 'Vendor'; outWhere = boss; outBoss = ''; }
    else if (CRAFTS.indexOf(lw) >= 0) { src = 'Crafted'; outWhere = w; outBoss = ''; }
    else if (!w || w === '—') src = 'Other';
    else { src = 'Dungeon'; outBoss = boss.replace(/\s*\((upper|lower) spire\)\s*$/i, ''); }
    var row = { slot: slot, item: item.trim(), src: src, where: outWhere, boss: outBoss, dlevel: dlevel, levels: levels };
    if (itemId) row.id = String(itemId);
    if (questId) row.qlink = questId;
    return row;
  }
  function tableText(line) {
    var c = cells(line);
    if (c === null) return plain(line);
    if (!c.length || HEADER_CELLS.indexOf((c[0] || '').toLowerCase()) >= 0) return '';
    return c.filter(function (x) { return x && x !== '—'; }).join(' · ');
  }

  function parseGuide(text, faction) {
    var res = { found: {}, text: {}, gear: {}, cls: null, spec: null, fac: null, codeQuests: {}, codeDrops: {} };
    var lines = String(text || '').split(/\r?\n/);
    var cap = function (w) { return w.toLowerCase().replace(/\b\w/g, function (c) { return c.toUpperCase(); }); };
    var titleRe = /^(warrior|paladin|hunter|rogue|priest|shaman|mage|warlock|druid)\s*[—–-]\s*([a-z ]+?)\s*(?:\((alliance|horde)\))?\s*$/i;
    var titleLine = -1, tm = null;
    for (var t = 0; t < Math.min(lines.length, 8) && !tm; t++) { tm = titleRe.exec(plain(lines[t])); if (tm) titleLine = t; }
    var codeHead = /GT1\^[^\^\n]*\^([AHB])/.exec(text || '');
    if (tm) {
      res.cls = cap(tm[1]); res.spec = cap(tm[2]);
      res.fac = tm[3] ? (tm[3].toLowerCase() === 'horde' ? 'H' : 'A') : (codeHead ? codeHead[1] : faction);
      if (CLASSES[res.cls] && CLASSES[res.cls].indexOf(res.spec) < 0) res.spec = null;
    }
    // The guide's own Loot Trail code knows the quest and item IDs.
    var cm = /GT1\^[^\n\r]*/.exec(text || '');
    if (cm) {
      res.found.code = true;
      cm[0].split('~').slice(1).forEach(function (p) {
        var f = p.split('^'), dm = /^D(\d+)$/.exec(f[0]);
        if (dm && f[2]) res.codeDrops[f[2].trim().toLowerCase()] = +dm[1];
        else if (/^\d+$/.test(f[0]) && f[2]) res.codeQuests[f[2].trim().toLowerCase()] = +f[0];
      });
    }
    var cur = 'summary', started = false, buf = {};
    function add(k, v) { if (!v) return; (buf[k] = buf[k] || []).push(v); }
    lines.forEach(function (raw, i) {
      var line = raw.replace(/ /g, ' ');
      var p = plain(line), low = p.toLowerCase().replace(/:$/, '');
      if (!p) return;
      if (i === titleLine) return;
      if (/^edited on\b/i.test(p)) return;
      if (/GT1\^/.test(p) || /^gear trail code/i.test(p) || /^copy this whole line/i.test(p)) return;
      if (cells(line) === null) {
        for (var h = 0; h < HEADS.length; h++) {
          // Short lines are headings; a few (like "Stat priority: ...") carry their text on the same line.
          if ((p.length < 80 && HEADS[h][0].test(low.replace(/\s*\(.*\)\s*$/, ''))) || (HEADS[h][2] && HEADS[h][0].test(low))) {
            cur = HEADS[h][1]; started = true; res.found[cur] = true;
            if (HEADS[h][2] && cur !== 'skip') add(cur, p);
            return;
          }
        }
        if (cur === 'rotation' && /^dungeons?\b/.test(low)) { cur = 'dungeons'; res.found.dungeons = true; add('dungeons', p); return; }
      }
      if (cur.indexOf('g:') === 0) {
        var c = cells(line);
        if (!c || !c.length || HEADER_CELLS.indexOf((c[0] || '').toLowerCase()) >= 0) return;
        var b = cur.slice(2), g = res.gear[b] = res.gear[b] || {};
        var row = gearRow(c, b === 'lvl');
        if (!row) return;
        var s = slotName(row.slot, g);
        if (!s || g[s]) return;
        if (row.qlink) { res.codeQuests[row.item.toLowerCase()] = row.qlink; delete row.qlink; }
        delete row.slot; g[s] = row;
        return;
      }
      if (cur === 'skip' || cur === 'gear-intro' || cur === 'questlist') return;
      if (cur === 'summary' && started) return;
      add(cur, tableText(line));
    });
    Object.keys(buf).forEach(function (k) { if (k !== 'skip') res.text[k] = buf[k].join('\n'); });
    if (res.text.summary) res.found.summary = true;
    return res;
  }

  function prompt(d) {
    var armor = ARMOR_TEXT[d.cls];
    return [
      'Make a WoW Forever class guide for a ' + d.spec + ' ' + d.cls + ' (' + FAC[d.faction] + '), made by ' + (d.author || 'me') + '.',
      'Give it back as markdown, with exactly these headings in this order, so the Loot Trail guide builder can read it:',
      '',
      '# ' + title(d),
      'Edited on <today\'s date>',
      'One short paragraph: role, talents and playstyle.' + ((d.text.summary || '').trim() ? ' Use this: ' + d.text.summary.trim() : ''),
      '## Leveling tips (table: Level | Task | Description)',
      '## Gear, starting with one line "Stat priority: ..."',
      '### Leveling gear (table: Levels | Slot | Item | Where to get it | AH price)',
      '#### Level 20, #### Level 30, #### Level 40, #### Level 50 and ### Pre-raid best in slot, each a table: Slot | Item | Where to get it | Boss / source | Drop chance | Dungeon level | AH price.',
      '   "Where to get it" is the dungeon name, Quest, Vendor, or the crafting profession. For a quest, "Boss / source" is the quest name with its zone in brackets. One row per slot; list Finger and Trinket twice.',
      '   Only gear this class will use: ' + armor + ' armor, and weapons it can use.',
      '   In every gear table, write each item as a Wowhead link with its item ID, like [Nacreous Shell Necklace](https://www.wowhead.com/classic/item=12345). For a quest, link the quest the same way (quest=12345). Use the exact in-game names.',
      '#### Quest rewards checklist (one line per quest: Zone: Quest name → Item (level))',
      '### Consumables and enchants (table: Type | Item | Effect)',
      '## Combat: ### Specializations (table: Spec | Role | Best for | Notes), ### Leveling talents (table: Levels | Talent | Tree | Ranks | What it does), ### Endgame build, ### Rotation (Solo: numbered list, then Dungeons: numbered list)',
      '## Professions (table: Profession | Why it suits the class | Leveling tips), then ### What to look out for (bullets)',
      '## Misc: ### Add-ons (table: Add-on | What it does), ### Notes (bullets), ### Sources (bullets with links)',
      '',
      'Use WoW Forever sources (Wowhead\'s WoW Forever pages first) for items, quests and drop chances.'
    ].join('\n');
  }

  // ---------------------------------------------------------------- rendering
  function nav() {
    Array.prototype.forEach.call(document.querySelectorAll('.nav a'), function (a) {
      a.classList.toggle('on', a.getAttribute('data-page') === S.page);
    });
  }
  function render() {
    nav();
    var app = el('app');
    if (S.page === 'make') app.innerHTML = renderMake();
    else app.innerHTML = renderFind();
    if (S.page === 'find') fillFind();
    else refreshSide();
  }

  // ---- Find a guide
  function renderFind() {
    var f = S.find;
    return '<div class="cover"><img src="media/cover.jpg" alt="Loot Trail for WoW Forever"></div>' +
      '<div class="panel">' +
      '<h2>Find a guide</h2>' +
      '<p class="muted">Pick your class, spec and faction. Copy the code, then paste it into the Loot Trail tab in your quest log.</p>' +
      '<div class="grid">' +
        '<label class="field">Class<select data-f="cls">' + opts(Object.keys(CLASSES), f.cls) + '</select></label>' +
        '<label class="field">Spec<select data-f="spec">' + opts(CLASSES[f.cls], f.spec) + '</select></label>' +
        '<label class="field">Faction<select data-f="faction">' + opts([['A', 'Alliance'], ['H', 'Horde']], f.faction) + '</select></label>' +
      '</div>' +
      '<div id="find-result" class="list"><p class="muted">Loading guides…</p></div>' +
      '</div>' +
      '<div class="panel"><h3>All guides</h3>' +
      '<label class="field">Search guides<input id="maker-search" type="search" placeholder="Creator, class or spec, like Jemxas, Paladin or Protection" value="' + esc(S.makerSearch || '') + '" autocomplete="off"></label>' +
      '<div id="all-guides" class="cards"></div></div>';
  }
  function fillFind() {
    loadGuides().then(function (all) {
      var f = S.find;
      var mine = all.filter(function (g) { return g.class === f.cls && g.spec === f.spec && (g.faction === f.faction || g.faction === 'B'); });
      var box = el('find-result'); if (!box) return;
      if (!mine.length) {
        box.innerHTML = '<div class="note bad"><span class="dot">!</span><span><b>Guide not available yet</b>' +
          'Nobody has made a ' + esc(f.spec + ' ' + f.cls + ' (' + FAC[f.faction] + ')') + ' guide yet. Guides get added as people need them. ' +
          'You can make it with Claude and submit it.</span></div>' +
          '<div class="row"><button class="btn gold" data-act="make-this">Make this guide</button></div>';
      } else {
        box.innerHTML = '<div class="cards">' + mine.map(function (g) { return guideCard(g, true); }).join('') + '</div>';
        mine.forEach(function (g) { fillCard(g.slug); });
      }
      fillAll(all);
    });
  }
  // All guides, narrowed by the search box: every word typed has to match the
  // guide's creator, class, spec or faction ("rogue routuro" finds Routuro's rogues).
  function fillAll(all) {
      var allBox = el('all-guides');
      var q = String(S.makerSearch || '').trim().toLowerCase();
      var words = q ? q.split(/\s+/) : [];
      var shown = words.length ? all.filter(function (g) {
        var hay = [g.madeBy, g.class, g.spec, FAC[g.faction]].join(' ').toLowerCase();
        return words.every(function (w) { return hay.indexOf(w) >= 0; });
      }) : all;
      if (allBox) allBox.innerHTML = shown.length ? shown.map(function (g) {
        return '<button class="card" data-act="pick-guide" data-slug="' + esc(g.slug) + '" style="text-align:left">' +
          '<b style="color:#fff">' + esc(g.class + ' — ' + g.spec + ' (' + FAC[g.faction] + ')') + '</b>' +
          '<span class="by">Made by ' + esc(g.madeBy) + ' · updated ' + esc(g.updated) + '</span></button>';
      }).join('') : '<p class="muted">' + (q ? 'No guides match "' + esc(S.makerSearch.trim()) + '".' : 'No guides yet.') + '</p>';
  }
  function guideCard(g, full) {
    var hi = S.focus === g.slug ? ' hi' : '';
    return '<div class="card' + hi + '" id="card-' + esc(g.slug) + '">' +
      '<div><h3>' + esc(g.class + ' — ' + g.spec + ' (' + FAC[g.faction] + ')') + '</h3>' +
      '<span class="by">Made by ' + esc(g.madeBy) + ' · updated ' + esc(g.updated) + '</span></div>' +
      '<div class="note good"><span class="dot">✓</span><span><b>Guide ready</b>Its full guide code is ready to copy.</span></div>' +
      '<div class="code" data-code="' + esc(g.slug) + '">Loading the code…</div>' +
      '<div class="row"><button class="btn gold" data-act="copy-full" data-slug="' + esc(g.slug) + '">Copy full guide code</button>' +
      '<button class="btn" data-act="share" data-slug="' + esc(g.slug) + '">Copy share link</button></div>' +
      '<p class="muted small">The whole guide and its gear by level.</p>' +
      // The short gear-only code, until everyone is on a Loot Trail that reads full codes.
      '<p class="muted small">Still on Gear Trail 1.3? <a href="#" data-act="copy-guide" data-slug="' + esc(g.slug) + '">Copy the older gear code</a></p></div>';
  }
  function fillCard(slug) {
    loadGuide(slug).then(function (g) {
      var box = document.querySelector('[data-code="' + slug + '"]');
      if (box) box.textContent = g.gt2 || g.gt1 || 'Code not available.';
      // A guide without a full code yet: say so, and the button copies the gear code it has.
      if (!g.gt2) {
        var btn = document.querySelector('[data-act="copy-full"][data-slug="' + slug + '"]');
        if (btn) btn.textContent = 'Copy gear code';
        var note = document.querySelector('#card-' + slug + ' .note');
        if (note) note.innerHTML = '<span class="dot">!</span><span><b>Gear code only</b>This guide has no full guide code yet. Its gear code works with Gear Trail 1.3 and the beta.</span>';
        var old = document.querySelector('#card-' + slug + ' [data-act="copy-guide"]');
        if (old && old.parentNode) old.parentNode.remove();
      }
    }).catch(function () {
      var box = document.querySelector('[data-code="' + slug + '"]');
      if (box) { box.textContent = 'Code not available. This guide file couldn\'t be loaded.'; box.classList.add('off'); }
    });
  }

  // ---- Make a guide
  function renderMake() {
    var d = S.draft;
    var html = '<div class="row"><span class="muted">Start by</span>' +
      pill('mode', 'import', 'Importing a Claude guide', S.mode === 'import') +
      pill('mode', 'hand', 'Filling it in by hand', S.mode === 'hand') +
      '<span style="flex:1"></span><button class="btn" data-act="new-draft">Start over</button></div>';
    if (S.mode === 'hand') {
      html += '<div class="steps" role="tablist">' + STEPS.map(function (s, i) {
        return '<button class="pill' + (S.step === s[0] ? ' on' : '') + '" data-act="step" data-v="' + s[0] + '"><span class="n">' + (i + 1) + '</span>' + s[1] + '</button>';
      }).join('') + '</div>';
    }
    html += '<div class="cols"><div class="col-main panel">' + (S.mode === 'import' ? renderImport(d) : renderStep(d)) + '</div>' +
      '<div class="col-side" id="side"></div></div>';
    return html;
  }
  function pill(act, v, label, on, extra) {
    return '<button class="pill' + (extra || '') + (on ? ' on' : '') + '" data-act="' + act + '" data-v="' + esc(v) + '">' + esc(label) + '</button>';
  }
  function overviewFields(d) {
    return '<div class="grid">' +
      '<label class="field">Class<select data-d="cls">' + opts(Object.keys(CLASSES), d.cls) + '</select></label>' +
      '<label class="field">Spec<select data-d="spec">' + opts(CLASSES[d.cls], d.spec) + '</select></label>' +
      '<label class="field">Faction<select data-d="faction">' + opts([['A', 'Alliance'], ['H', 'Horde'], ['B', 'Both']], d.faction) + '</select></label>' +
      '<label class="field">Made by<input data-d="author" value="' + esc(d.author) + '" placeholder="Your name"></label>' +
      '</div>' + textField('summary', d) +
      '<div id="avail"></div>';
  }
  function textField(key, d) {
    var t = TEXT.filter(function (x) { return x[0] === key; })[0];
    return '<label class="field">' + esc(t[1]) + '<textarea data-t="' + key + '" rows="' + t[4] + '" placeholder="' + esc(t[3]) + '">' + esc(d.text[key] || '') + '</textarea></label>';
  }
  function renderImport(d) {
    var res = S.pasted.trim() ? parseGuide(S.pasted, d.faction) : null;
    var html = '<h2>Import a Claude guide</h2>' +
      '<p class="muted">Ask Claude for a guide using the prompt below, paste the guide back here, and the builder fills in every step.</p>' +
      '<h3>1. Overview: pick your guide</h3>' + overviewFields(d) +
      '<h3>2. Ask Claude for the guide</h3>' +
      '<p class="muted">This prompt follows the guide template and changes as you pick. Copy it into Claude.</p>' +
      '<textarea class="box code" readonly rows="8" style="height:auto">' + esc(prompt(d)) + '</textarea>' +
      '<div class="row"><button class="btn gold" data-act="copy-prompt">Copy prompt</button></div>' +
      '<h3>3. Paste the guide</h3>' +
      '<p class="muted">Paste Claude\'s whole reply, or a guide doc\'s tab. If tables come in as one cell per line, use the doc\'s Export, then Markdown, and paste that.</p>' +
      '<textarea class="box" id="paste" rows="7" placeholder="Paste the guide here">' + esc(S.pasted) + '</textarea>' +
      '<div class="row"><span class="muted small" id="paste-count">' + (S.pasted ? S.pasted.length.toLocaleString() + ' characters pasted' : 'Nothing pasted yet') + '</span></div>';
    if (res) {
      var keys = ['summary', 'tips', 'stats', 'g:lvl', 'g:20', 'g:30', 'g:40', 'g:50', 'questlist', 'g:bis', 'consumables', 'specs', 'talents', 'endgame', 'rotation', 'prof', 'addons', 'notes', 'sources', 'code'];
      var n = 0;
      var items = keys.map(function (k) {
        var ok = !!res.found[k]; if (ok) n++;
        var name = k === 'summary' ? 'Role line' : SECTION_NAMES[k];
        var extra = '';
        if (ok && k.indexOf('g:') === 0) extra = ' (' + Object.keys(res.gear[k.slice(2)] || {}).length + ' items)';
        if (ok && k === 'code') extra = ' (quest and item IDs)';
        return '<div class="li' + (ok ? '' : ' bad') + '"><span class="dot ' + (ok ? 'good' : 'bad') + '">' + (ok ? '✓' : '!') + '</span><span>' +
          '<b style="color:#fff">' + esc(name) + esc(extra) + '</b><br><span class="muted small">' + (ok ? 'Found' : 'Not in this paste. You can fill it in by hand after.') + '</span></span></div>';
      }).join('');
      html += '<h3>4. What the builder found</h3>' +
        '<p class="muted">' + (res.cls ? 'Guide: ' + esc(res.cls + ' — ' + (res.spec || '?') + ' (' + FAC[res.fac] + ')') + ' · ' : 'No guide title found. · ') + n + ' of ' + keys.length + ' sections found.</p>' +
        '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(240px,1fr))">' + items + '</div>' +
        '<div class="row"><button class="btn gold" data-act="fill">Fill the builder from this guide</button></div>';
    }
    return html;
  }
  function renderStep(d) {
    var s = S.step;
    if (s === 'overview') return '<h2>Overview</h2><p class="muted">The top of the guide template: its name, faction, and a line on the role.</p>' + overviewFields(d) +
      '<div class="note"><span class="dot">i</span><span><b>Armor and weapon rule</b>A ' + esc(d.cls) + ' guide should only list ' + esc(ARMOR_TEXT[d.cls]) + ' armor, and weapons a ' + esc(d.cls) + ' can use. The checks warn about anything else.</span></div>';
    if (s === 'gear') return renderGear(d);
    if (s === 'check') return '<h2>Check and copy</h2><p class="muted">Fix anything red before you share the code. Loot Trail will still load it, but players see the gaps.</p><div class="list" id="checks"></div>';
    if (s === 'submit') return renderSubmit(d);
    var fields = TEXT.filter(function (t) { return t[2] === s; });
    return '<h2>' + esc(STEPS.filter(function (x) { return x[0] === s; })[0][1]) + '</h2><p class="muted">' + esc(STEP_INFO[s] || '') + ' This text shows in the guide, and in Loot Trail\'s Guide tab once Loot Trail can read full guide codes.</p>' +
      fields.map(function (t) { return textField(t[0], d); }).join('');
  }
  function renderGear(d) {
    var b = S.bracket, g = d.gear[b] || {};
    var rows = SLOTS.map(function (slot) {
      var r = g[slot] || {};
      var src = r.src || 'Quest';
      var hint = src === 'Quest' ? 'Quest name (Zone), or the Wowhead link' : src === 'Dungeon' ? 'Dungeon' : src === 'Crafted' ? 'Profession' : 'Where to get it';
      return '<div class="tr"><span class="slot">' + esc(slot) + '</span>' +
        '<span><input class="item" data-g="item" data-s="' + esc(slot) + '" value="' + esc(r.item || '') + '" placeholder="No guide item" aria-label="' + esc(slot) + ' item"><span class="chip-slot" data-chip="' + esc(slot) + '"></span></span>' +
        '<select data-g="src" data-s="' + esc(slot) + '" aria-label="' + esc(slot) + ' source">' + opts(SOURCES, src) + '</select>' +
        '<input data-g="where" data-s="' + esc(slot) + '" value="' + esc(r.where || '') + '" placeholder="' + esc(hint) + '" aria-label="' + esc(slot) + ' where">' +
        '<input data-g="boss" data-s="' + esc(slot) + '" value="' + esc(r.boss || '') + '" placeholder="' + (src === 'Dungeon' ? 'Boss' : '') + '" aria-label="' + esc(slot) + ' boss"' + (src === 'Dungeon' ? '' : ' disabled') + '></div>';
    }).join('');
    return '<h2>Gear</h2><p class="muted">In the same order as the guide template\'s Gear section: stat priority, the gear tables, then consumables. The quest rewards checklist builds itself from the quest items.</p>' +
      textField('stats', d) +
      '<div class="note"><span class="dot">i</span><span><b>Armor and weapon rule</b>Only ' + esc(ARMOR_TEXT[d.cls]) + ' armor, and weapons a ' + esc(d.cls) + ' can use.</span></div>' +
      '<div class="row"><h3 style="flex:1">' + esc(bracketName(b)) + ' gear</h3>' +
      BRACKETS.map(function (x) { return pill('bracket', x[0], x[1], b === x[0], ' sm'); }).join('') + '</div>' +
      '<p class="muted small">For each slot: the item, where it comes from, and the quest (name or Wowhead link) or the dungeon and boss. Leave a slot empty if the guide has nothing for it.</p>' +
      '<div class="tbl-wrap"><div class="tbl"><div class="tr th"><span>Slot</span><span>Item</span><span>From</span><span>Quest or dungeon</span><span>Boss</span></div>' + rows + '</div></div>' +
      '<h3>Quest rewards checklist</h3><div class="list" id="questlist"></div>' +
      textField('consumables', d);
  }
  function renderSubmit(d) {
    return '<h2>Submit your guide</h2>' +
      '<p class="muted">Share your guide so everyone can pick it. Loot Trail checks it automatically, and if it passes it shows up in the guide list with your name on it, no waiting.</p>' +
      '<div class="row">' + pill('kind', 'new', 'New guide', S.kind === 'new', ' sm') + pill('kind', 'update', 'Update a guide I made', S.kind === 'update', ' sm') + '</div>' +
      '<label class="field">' + (S.kind === 'update' ? 'What changed in this update?' : 'Anything players should know about this guide? (optional)') +
      '<textarea id="submit-note" rows="3">' + esc(S.note) + '</textarea></label>' +
      '<div class="list">' +
        '<div class="li"><span class="dot">1</span><span><b style="color:#fff">Press Publish guide</b><span class="muted small">It copies your guide and opens a "Publish a guide" page on GitHub. Sign in to GitHub first if it asks (it\'s free).</span></span></div>' +
        '<div class="li"><span class="dot">2</span><span><b style="color:#fff">Paste and press Create</b><span class="muted small">Click in the box, paste (Ctrl+V) and press "Create".</span></span></div>' +
        '<div class="li"><span class="dot">3</span><span><b style="color:#fff">It\'s checked and published</b><span class="muted small">In a minute or two it shows in the guide list with "Made by ' + esc(d.author || 'you') + '". If something needs fixing, a reply on that page says what.</span></span></div>' +
      '</div>' +
      '<div class="row"><button class="btn gold" data-act="publish">Publish guide</button>' +
      '<button class="btn" data-act="download">Download guide file</button></div>' +
      '<p class="muted small">To update a guide later, publish it again with the same name under "Made by", from the same GitHub account.</p>';
  }

  // The right-hand panel: codes, counts and the parts that change while typing.
  function refreshSide() {
    var d = S.draft, side = el('side'); if (!side) return;
    var rows = resolve(d), gt1 = buildGT1(d, rows), gt2 = buildGT2(d, rows), list = checks(d, rows);
    var warns = list.filter(function (c) { return c[0] === 'warn'; }).length;
    var q = rows.filter(function (x) { return x.r.src === 'Quest' && x.qid; }).length;
    var dr = rows.filter(function (x) { return x.r.src === 'Dungeon'; }).length;
    var has = rows.length > 0;
    side.innerHTML = '<div class="panel"><h3>Your full guide code</h3>' +
      '<p class="muted small">' + esc(title(d)) + ' · Made by ' + esc(d.author || '(add your name)') + '</p>' +
      '<p class="muted small">Holds the whole guide: every section above and the gear by level.</p>' +
      '<div class="code">' + esc(gt2) + '</div>' +
      '<div class="row"><button class="btn gold" data-act="copy-gt2">Copy full guide code</button><span class="muted small">' + gt2.length.toLocaleString() + ' characters</span></div>' +
      '<div class="stats"><span><b>' + rows.length + '</b> gear pieces</span><span><b>' + q + '</b> quests</span><span><b>' + dr + '</b> dungeon drops</span>' +
      '<span><b class="' + (warns ? 'bad' : '') + '">' + warns + '</b> to fix</span></div>' +
      // The short gear-only code, until everyone is on a Loot Trail that reads full codes.
      (has ? '<p class="muted small">Still on Gear Trail 1.3? <a href="#" data-act="copy-gt1">Copy the older gear code</a></p>' : '') + '</div>';
    var avail = el('avail');
    if (avail) loadGuides().then(function (all) {
      var mine = all.filter(function (g) { return g.class === d.cls && g.spec === d.spec && (g.faction === d.faction || g.faction === 'B'); });
      avail.innerHTML = mine.length
        ? '<div class="note good"><span class="dot">✓</span><span><b>A guide already exists</b>Made by ' + esc(mine.map(function (g) { return g.madeBy; }).join(', ')) + '. You can still make your own version.</span></div>'
        : '<div class="note bad"><span class="dot">!</span><span><b>Guide not available yet</b>Nobody has made this one. Yours would be the first.</span></div>';
    });
    var ch = el('checks');
    if (ch) ch.innerHTML = list.map(function (c) {
      var k = c[0] === 'ok' ? 'good' : c[0] === 'warn' ? 'bad' : '';
      return '<div class="li' + (c[0] === 'warn' ? ' bad' : '') + '"><span class="dot ' + k + '">' + (c[0] === 'ok' ? '✓' : c[0] === 'warn' ? '!' : 'i') + '</span><span>' + esc(c[1]) + '</span></div>';
    }).join('');
    var ql = el('questlist');
    if (ql) {
      var qs = rows.filter(function (x) { return x.r.src === 'Quest'; });
      ql.innerHTML = qs.length ? qs.map(function (x) {
        return '<div class="li"><span style="width:14px;height:14px;flex:none;border:1px solid var(--sel-line);border-radius:3px;margin-top:3px"></span><span style="flex:1;color:var(--gold)">' + esc(x.item) + '</span>' +
          '<span class="muted small">' + esc(bracketName(x.b)) + ' · ' + (x.qid ? 'Quest ' + x.qid : 'quest not found') + '</span></div>';
      }).join('') : '<p class="muted small">No quest items yet.</p>';
    }
    // Tags under each item: the quest or item ID the builder found.
    Array.prototype.forEach.call(document.querySelectorAll('[data-chip]'), function (span) {
      var slot = span.getAttribute('data-chip');
      var x = rows.filter(function (r) { return r.b === S.bracket && r.slot === slot; })[0];
      if (!x) { span.innerHTML = ''; return; }
      if (x.r.src === 'Quest') span.innerHTML = x.qid ? '<span class="chip good">Quest ' + x.qid + '</span>' : '<span class="chip bad">Quest not found</span>';
      else if (x.r.src === 'Dungeon') {
        // Not found by name: offer a box for the item's Wowhead link or ID. It stays while typing.
        var typed = itemIdFrom(x.r.id);
        if (x.itemID && !typed) span.innerHTML = '<span class="chip good">Item ' + x.itemID + '</span>';
        else if (!span.querySelector('input')) {
          span.innerHTML = '<span class="chip ' + (typed ? 'good' : 'bad') + '" data-idchip>' + (typed ? 'Item ' + typed : 'Item not found') + '</span>' +
            '<input class="item-id" data-g="id" data-s="' + esc(slot) + '" value="' + esc(x.r.id || '') + '" placeholder="Wowhead link or item ID" aria-label="' + esc(slot) + ' item ID">';
        } else {
          var c = span.querySelector('[data-idchip]');
          if (c) { c.className = 'chip ' + (typed ? 'good' : 'bad'); c.textContent = typed ? 'Item ' + typed : 'Item not found'; }
        }
      }
      else span.innerHTML = x.itemID ? '<span class="chip good">Item ' + x.itemID + '</span>' : '';
    });
  }

  // ---------------------------------------------------------------- events
  function setDraft(k, v) {
    var d = S.draft;
    d[k] = v;
    if (k === 'cls' && CLASSES[v].indexOf(d.spec) < 0) d.spec = CLASSES[v][0];
    save();
  }
  function download(name, text) {
    var a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([text], { type: 'application/json' }));
    a.download = name; document.body.appendChild(a); a.click();
    setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 500);
  }

  document.addEventListener('click', function (e) {
    var b = e.target.closest('[data-act]'); if (!b) return;
    if (b.tagName === 'A') e.preventDefault();   // the small 'older code' links aren't page links
    var act = b.getAttribute('data-act'), v = b.getAttribute('data-v');
    var d = S.draft;
    if (act === 'mode') { S.mode = v; render(); }
    else if (act === 'step') { S.step = v; render(); }
    else if (act === 'bracket') { S.bracket = v; render(); }
    else if (act === 'kind') { S.kind = v; render(); }
    else if (act === 'new-draft') {
      if (confirmReset()) { S.draft = blankDraft(); S.pasted = ''; save(); render(); }
    }
    else if (act === 'copy-prompt') copy(prompt(d), 'Prompt copied');
    else if (act === 'copy-gt1') copy(buildGT1(d, resolve(d)), 'Code copied');
    else if (act === 'copy-gt2') copy(buildGT2(d, resolve(d)), 'Full guide code copied');
    else if (act === 'fill') {
      var res = parseGuide(S.pasted, d.faction);
      if (res.cls) { d.cls = res.cls; d.faction = res.fac; if (res.spec) d.spec = res.spec; }
      Object.keys(res.text).forEach(function (k) { d.text[k] = res.text[k]; });
      Object.keys(res.gear).forEach(function (k) { d.gear[k] = res.gear[k]; });
      d.codeQuests = res.codeQuests; d.codeDrops = res.codeDrops;
      d.imported = Object.keys(res.found).filter(function (k) { return SECTION_NAMES[k] || k === 'summary' || k === 'dungeons'; }).length;
      save(); S.mode = 'hand'; S.step = 'check'; render(); window.scrollTo(0, 0);
    }
    else if (act === 'download') {
      var rows = resolve(d), by = d.author || 'unknown';
      var file = { slug: slugOf(d, by), class: d.cls, spec: d.spec, faction: d.faction, madeBy: by,
        updated: new Date().toISOString().slice(0, 10), kind: S.kind, note: S.note,
        gt1: buildGT1(d, rows), gt2: buildGT2(d, rows), draft: d };
      download(file.slug + '.json', JSON.stringify(file, null, 1));
    }
    else if (act === 'publish') {
      var rows2 = resolve(d), by2 = (d.author || '').trim();
      if (!by2) { toast('Add your name under "Made by" in the Overview first'); return; }
      var sub = { gearTrailGuide: 1, class: d.cls, spec: d.spec, faction: d.faction, madeBy: by2, kind: S.kind, note: S.note || '',
        gt1: buildGT1(d, rows2), gt2: buildGT2(d, rows2) };
      var text = JSON.stringify(sub);
      var url = 'https://github.com/' + REPO + '/issues/new?template=submit-guide.yml&title=' +
        encodeURIComponent('Guide: ' + d.spec + ' ' + d.cls + ' (' + FAC[d.faction] + ') by ' + by2);
      // Copy during the click (phones only allow it then), then open GitHub.
      copy(text, 'Guide copied: paste it on the GitHub page');
      window.open(url, '_blank', 'noopener');
    }
    else if (act === 'make-this') {
      d.cls = S.find.cls; d.spec = S.find.spec; d.faction = S.find.faction; save();
      location.hash = '#/make';
    }
    else if (act === 'pick-guide') { location.hash = '#/guide/' + b.getAttribute('data-slug'); }
    else if (act === 'copy-guide' || act === 'copy-full') {
      // Copy straight from the click when the guide is already loaded (phones
      // only allow copying during the tap itself), otherwise once it loads.
      var slug = b.getAttribute('data-slug');
      var go = function (g) {
        if (act === 'copy-full' && g.gt2) copy(g.gt2, 'Full guide code copied');
        else if (g.gt1) copy(g.gt1, 'Gear code copied');
        else toast('This guide has no code yet');
      };
      if (DATA.guideFiles[slug]) go(DATA.guideFiles[slug]); else loadGuide(slug).then(go);
    }
    else if (act === 'share') {
      copy(location.href.split('#')[0] + '#/guide/' + b.getAttribute('data-slug'), 'Share link copied');
    }
  });
  function confirmReset() { return window.confirm ? window.confirm('Clear this guide and start over?') : true; }

  document.addEventListener('change', function (e) {
    var t = e.target;
    if (t.hasAttribute('data-f')) {
      S.find[t.getAttribute('data-f')] = t.value;
      if (t.getAttribute('data-f') === 'cls') S.find.spec = CLASSES[t.value][0];
      S.focus = ''; render();
    } else if (t.hasAttribute('data-d') && t.tagName === 'SELECT') {
      setDraft(t.getAttribute('data-d'), t.value); render();
    } else if (t.getAttribute('data-g') === 'src') {
      gearSet(t.getAttribute('data-s'), 'src', t.value); render();
    }
  });
  document.addEventListener('input', function (e) {
    var t = e.target;
    if (t.hasAttribute('data-d')) { setDraft(t.getAttribute('data-d'), t.value); refreshSide(); }
    else if (t.hasAttribute('data-t')) { S.draft.text[t.getAttribute('data-t')] = t.value; save(); refreshSide(); }
    else if (t.hasAttribute('data-g')) { gearSet(t.getAttribute('data-s'), t.getAttribute('data-g'), t.value); refreshSide(); }
    else if (t.id === 'paste') {
      var hadText = !!S.pasted.trim(); S.pasted = t.value;
      var c = el('paste-count'); if (c) c.textContent = S.pasted.length.toLocaleString() + ' characters pasted';
      if (!!S.pasted.trim() !== hadText || S.pasted.length - (t._last || 0) > 50) { t._last = S.pasted.length; renderKeepPaste(); }
    }
    else if (t.id === 'submit-note') { S.note = t.value; }
    else if (t.id === 'maker-search') { S.makerSearch = t.value; loadGuides().then(fillAll); }
  });
  // Re-draw the import panel after a paste, keeping the cursor in the paste box.
  function renderKeepPaste() {
    render();
    var p = el('paste'); if (p) { p.focus(); p.setSelectionRange(p.value.length, p.value.length); }
  }
  function gearSet(slot, field, value) {
    var g = S.draft.gear[S.bracket] = S.draft.gear[S.bracket] || {};
    var r = g[slot] = g[slot] || { item: '', src: 'Quest', where: '', boss: '' };
    r[field] = value;
    if (!r.item && !r.where && !r.boss && field !== 'src') delete g[slot];
    save();
  }

  // ---------------------------------------------------------------- routing
  function route() {
    var h = location.hash || '#/find';
    var m = /^#\/guide\/([a-z0-9-]+)/.exec(h);
    if (m) {
      S.page = 'find'; S.focus = m[1];
      loadGuides().then(function (all) {
        var g = all.filter(function (x) { return x.slug === m[1]; })[0];
        if (g) S.find = { cls: g.class, spec: g.spec, faction: g.faction === 'B' ? 'A' : g.faction };
        render();
      });
      return;
    }
    S.page = /^#\/make/.test(h) ? 'make' : 'find';
    render();
  }
  window.addEventListener('hashchange', route);
  loadLookups().then(function () { if (S.page === 'make') refreshSide(); });
  route();

  // For tests.
  window.GearTrailBuilder = { parseGuide: parseGuide, resolve: resolve, buildGT1: buildGT1, buildGT2: buildGT2, checks: checks, prompt: prompt, state: S, data: DATA };
})();
