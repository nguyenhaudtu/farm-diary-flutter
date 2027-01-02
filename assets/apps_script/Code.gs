/**
 * ============================================================
 *  NHẬT KÝ NÔNG NGHIỆP - BACKEND (Google Apps Script) v1.0
 * ============================================================
 *  Lưu trữ : Google Sheets (mỗi bảng 1 sheet) + Google Drive (ảnh)
 *  Nhắc    : Google Calendar (chuông báo thật)
 *  Thời tiết: Open-Meteo (trigger tự chạy mỗi sáng)
 *
 *  Hàm chạy tay từ trình soạn thảo:
 *    setup()            - chạy 1 lần đầu (tạo Sheet, thư mục Drive, Lịch, mã khóa)
 *    installTriggers()  - cài trigger lấy thời tiết hằng ngày
 *    selfTest()         - kiểm tra ghi/đọc
 *    showKey()          - xem lại mã khóa
 *    changeAccessKey()  - đổi mã khóa (sửa NEW_ACCESS_KEY bên dưới trước)
 *    dumpHeaders()      - in cấu trúc các tab của file nhật ký cũ (để chuẩn bị nạp dữ liệu)
 *
 *  API (POST text/plain, body JSON): { key, action, ... }
 *    ping | pull | push | uploadImage | getImage | deleteImage
 *    stockReport | fetchWeather | resyncCalendar | backupNow | listBackups | getBackup | appUpdate
 *    listDevices | wipeDevice | forgetDevice   (1.16.0: danh sách máy + xóa dữ liệu máy từ xa)
 *  1.17.0: lô thêm cột treeRows (sơ đồ hàng cây, JSON) — tự chèn vào Sheet cũ.
 *  1.18.0: công thêm cột paidBy (đã trả bởi phiếu nào), trả công thêm cột debt (phần trả nợ);
 *          ảnh gửi lại không tạo thêm tệp trùng trên Drive;
 *          cleanupSheet() - chạy tay: sao lưu rồi dọn dòng trống.
 *  1.19.0: chỉ bản app mới nhất được đồng bộ (bản cũ bị từ chối, mã lỗi OLD_APP);
 *          allowOldApps() / blockOldApps() - chạy tay: tắt / bật lại việc chặn.
 */

const VERSION = '1.19.0';
const SOURCE_SHEET_ID = '';   // file nhật ký cũ (để nạp dữ liệu)
const TZ = 'Asia/Ho_Chi_Minh';
const ROOT_NAME = 'NhatKyNongNghiep';
const REMIND_MINUTES = [0, 720];   // chuông: đúng giờ + 12 tiếng trước
const MAX_IMAGE_BYTES = 3 * 1024 * 1024;
const NEW_ACCESS_KEY = '';         // điền mã mới rồi chạy changeAccessKey()

/* ---------- LƯỢC ĐỒ BẢNG (tên cột, kiểu: s=chuỗi, n=số, b=đúng/sai, j=JSON) ----------
 * Mọi bảng tự có thêm: id (đầu) và updatedAt, syncedAt, deleted (cuối). */
const SCHEMA = {
  settings:        [['value','s']],
  plots:           [['name','s'],['areaHa','n'],['treeCount','n'],['note','s'],['treeRows','j']],
  seasons:         [['name','s'],['startDate','s'],['endDate','s'],['note','s']],
  cycles:          [['plotId','s'],['seasonId','s'],['bloomStartDate','s'],['pollinationDate','s'],['note','s']],
  items:           [['kind','s'],['name','s'],['group','s'],['unit','s'],['price','n'],['composition','s'],
                    ['phiDays','n'],['minStock','n'],['note','s'],['images','j'],['lastInDate','s'],['usage','s'],['doseQty','n'],['doseUnit','s'],['waterL','n'],['methods','j']],
  stock_moves:     [['itemId','s'],['type','s'],['qty','n'],['unitCost','n'],['date','s'],['source','s'],['note','s']],
  shifts:          [['date','s'],['startTime','s'],['endTime','s'],['stage','s'],['batchNo','n'],['workTypes','j'],
                    ['plotIds','j'],['weather','s'],['tempManual','n'],['cycleId','s'],['note','s'],['images','j'],
                    ['remindAfterDays','n'],['costSplit','s'],['title','s'],['remind','j'],['waterMin','n'],['recipeId','s'],['tplName','s'],['endDate','s'],['doing','b'],['mix','j'],['ser','j'],['som','b'],['status','s']],
  shift_items:     [['shiftId','s'],['itemId','s'],['qty','n'],['unitCostSnap','n'],['amount','n']],
  labor:           [['shiftId','s'],['worker','s'],['kind','s'],['units','n'],['unitPrice','n'],['amount','n'],['note','s'],['task','s'],['paidBy','s']],
  reminders:       [['type','s'],['dueDate','s'],['fromShiftId','s'],['status','s'],['content','s'],['calendarEventId','s'],['edited','b']],
  weather_daily:   [['date','s'],['tmin','n'],['tmax','n'],['tmean','n'],['rain','n'],['source','s'],['isForecast','b']],
  harvest_batches: [['seasonId','s'],['batchNo','n'],['date','s'],['cycleId','s'],['note','s']],
  harvest_grades:  [['batchId','s'],['grade','s'],['kg','n'],['pricePerKg','n']],
  stage_guides:    [['stage','s'],['anchor','s'],['fromDay','n'],['toDay','n'],['task','s'],['suggestion','s']],
  recipes:         [['name','s'],['kind','s'],['stage','s'],['lines','j'],['waterL','n'],['method','s'],['note','s']],
  payments:        [['worker','s'],['type','s'],['date','s'],['amount','n'],['note','s'],['periodFrom','s'],['periodTo','s'],['debt','n']],
  expenses:        [['date','s'],['category','s'],['name','s'],['amount','n'],['seasonId','s'],['note','s']]
};

/** Số dòng trống chừa sẵn ở cuối mỗi tab. */
const SPARE_ROWS = 200;

const _colsCache = {};
function cols_(table) {
  if (!_colsCache[table]) {
    _colsCache[table] = [['id','s']].concat(SCHEMA[table], [['updatedAt','n'],['syncedAt','n'],['deleted','b']]);
  }
  return _colsCache[table];
}

/* ============================ WEB APP ============================ */

function doGet() {
  return json_({ ok: true, app: 'Nhat ky nong nghiep', version: VERSION });
}

function doPost(e) {
  let res;
  try {
    const body = JSON.parse(e.postData.contents);
    checkKey_(body.key);
    res = { ok: true, data: dispatch_(body) };
  } catch (err) {
    res = { ok: false, error: String(err && err.message ? err.message : err) };
    if (err && err.code) { res.code = err.code; res.minBuild = err.minBuild; }
  }
  return json_(res);
}

function json_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj)).setMimeType(ContentService.MimeType.JSON);
}

/* ============================ CHẶN BẢN CŨ ============================
 * App (từ 2.37.0) gửi kèm `build` ở mọi lần gọi. Số bản cao nhất từng kết nối
 * lưu ở Script Property 'MIN_BUILD'; máy gửi số thấp hơn (hoặc không gửi) bị từ
 * chối. Chưa máy nào gửi `build` thì chưa chặn ai. Bản chạy thử gửi `dev: true`:
 * không bị chặn và không nâng mức. */
const OPEN_ACTIONS = ['ping', 'listDevices', 'wipeDevice', 'forgetDevice', 'appUpdate'];

/** null = cho qua; khác null = trả luôn kết quả này (máy cũ có lệnh xóa từ xa). */
function gate_(b) {
  if (OPEN_ACTIONS.indexOf(b.action) >= 0 || b.dev === true) return null;
  if (props_().getProperty('ALLOW_OLD') === '1') return null;
  const build = Math.floor(Number(b.build) || 0);
  const min = Number(props_().getProperty('MIN_BUILD')) || 0;
  if (build === min) return null;
  if (build > min) {
    withLock_(function () {
      if (build > (Number(props_().getProperty('MIN_BUILD')) || 0)) props_().setProperty('MIN_BUILD', String(build));
    });
    return null;
  }
  if (b.action === 'pull' && b.device) {
    // Vẫn ghi nhận máy, và lệnh xóa dữ liệu từ xa vẫn tới được máy bản cũ.
    const d = withLock_(function () { return touchDevice_(b.device); });
    if (d && d.wipe) return { tables: {}, cursor: Number(b.since) || 0, version: VERSION, device: d };
  }
  const err = new Error('Bản app trên máy này đã cũ. Cập nhật lên bản mới nhất để đồng bộ tiếp; dữ liệu chưa gửi vẫn còn trên máy.');
  err.code = 'OLD_APP';
  err.minBuild = min;
  throw err;
}

/** Chạy tay khi bản mới có lỗi: cho mọi bản app đồng bộ lại. */
function allowOldApps() { props_().setProperty('ALLOW_OLD', '1'); Logger.log('Đã tắt chặn bản cũ.'); }

/** Chạy tay: bật lại việc chặn bản cũ. */
function blockOldApps() {
  props_().deleteProperty('ALLOW_OLD');
  Logger.log('Đang chặn các bản dưới ' + (props_().getProperty('MIN_BUILD') || '(chưa có)') + '.');
}

function dispatch_(b) {
  const gated = gate_(b);
  if (gated) return gated;
  if (b.action !== 'ping') ensureSchema_();
  switch (b.action) {
    case 'ping':           return { pong: true, serverTime: Date.now(), version: VERSION };
    case 'pull':           return withLock_(function () {
                             const r = pull_(b.since);
                             if (b.device) r.device = touchDevice_(b.device);
                             return r;
                           });
    case 'listDevices':    return listDevices_();
    case 'wipeDevice':     return withLock_(function () { return wipeDevice_(b.id, b.on !== false); });
    case 'forgetDevice':   return withLock_(function () { return forgetDevice_(b.id); });
    case 'push':           return withLock_(function () { return applyOps_(b.ops || []); });
    case 'uploadImage':    return uploadImage_(b);
    case 'getImage':       return getImage_(b);
    case 'deleteImage':    return deleteImage_(b);
    case 'stockReport':    return withLock_(function () { return stockReport_(b.asOf); });
    case 'fetchWeather':   return withLock_(function () { return fetchWeather_(b.mode, b.from, b.to); });
    case 'resyncCalendar': return withLock_(resyncCalendar_);
    case 'dailyCheck':     return dailyCheck_(b);
    case 'backupNow':      return withLock_(backupNow_);
    case 'listBackups':    return listBackups_();
    case 'getBackup':      return getBackup_(b.id);
    case 'appUpdate':      return appUpdate_();
    default: throw new Error('Action không hợp lệ: ' + b.action);
  }
}

/* ============================ THIẾT BỊ ============================
 * Danh sách máy đã kết nối, lưu trong Script Properties 'DEVICES'
 * ({id: {id, name, platform, app, firstSeen, lastSeen, wipe, wipeAt}}).
 * Mỗi lần đồng bộ (pull) máy gửi kèm `device`; máy có cờ `wipe` sẽ tự xóa
 * sạch dữ liệu trên máy đó, gọi forgetDevice rồi ngắt kết nối. */
const MAX_DEVICES = 40;

function devices_() {
  try { return JSON.parse(props_().getProperty('DEVICES') || '{}') || {}; } catch (e) { return {}; }
}

function saveDevices_(all) {
  const list = Object.keys(all).map(function (k) { return all[k]; })
    .sort(function (a, b) { return (b.lastSeen || 0) - (a.lastSeen || 0); })
    .slice(0, MAX_DEVICES);
  const out = {};
  list.forEach(function (d) { out[d.id] = d; });
  props_().setProperty('DEVICES', JSON.stringify(out));
}

function str_(v, n) { return String(v === undefined || v === null ? '' : v).slice(0, n || 60); }

function touchDevice_(dev) {
  const id = str_(dev && dev.id, 40);
  if (!id) return null;
  const all = devices_();
  const now = Date.now();
  const cur = all[id] || { id: id, firstSeen: now };
  const name = str_(dev.name), platform = str_(dev.platform, 30), app = str_(dev.app, 30);
  // Chỉ ghi khi đổi thông tin hoặc quá 5 phút (giới hạn số lần ghi Properties).
  if (!all[id] || cur.name !== name || cur.platform !== platform || cur.app !== app ||
      now - (cur.lastSeen || 0) > 5 * 60 * 1000) {
    cur.name = name; cur.platform = platform; cur.app = app; cur.lastSeen = now;
    all[id] = cur;
    saveDevices_(all);
  }
  return { wipe: !!cur.wipe };
}

function listDevices_() {
  const all = devices_();
  return {
    devices: Object.keys(all).map(function (k) { return all[k]; })
      .sort(function (a, b) { return (b.lastSeen || 0) - (a.lastSeen || 0); })
  };
}

function wipeDevice_(id, on) {
  const all = devices_();
  if (!all[id]) throw new Error('Không tìm thấy máy này trong danh sách');
  if (on) { all[id].wipe = true; all[id].wipeAt = Date.now(); }
  else { delete all[id].wipe; delete all[id].wipeAt; }
  saveDevices_(all);
  return listDevices_();
}

/** Bỏ máy khỏi danh sách (máy tự gọi sau khi đã xóa dữ liệu, hoặc chủ vườn bỏ máy cũ). */
function forgetDevice_(id) {
  const all = devices_();
  if (all[id]) { delete all[id]; saveDevices_(all); }
  return listDevices_();
}

function withLock_(fn) {
  const lock = LockService.getScriptLock();
  lock.waitLock(28000);
  try { return fn(); } finally { lock.releaseLock(); }
}

function checkKey_(key) {
  const k = props_().getProperty('ACCESS_KEY') || '';
  const s = String(key || '');
  let diff = k.length ^ s.length;
  for (let i = 0; i < Math.min(k.length, s.length); i++) diff |= k.charCodeAt(i) ^ s.charCodeAt(i);
  if (!k || diff !== 0) throw new Error('Sai mã khóa');
}

/* ============================ SHEETS ============================ */

function props_() { return PropertiesService.getScriptProperties(); }

let _ss = null;
function ss_() {
  if (!_ss) {
    const id = props_().getProperty('SHEET_ID');
    if (!id) throw new Error('Chưa chạy setup()');
    _ss = SpreadsheetApp.openById(id);
  }
  return _ss;
}

function fromCell_(type, v) {
  if (type === 'n') return (v === '' || v === null || v === undefined) ? null : Number(v);
  if (type === 'b') return v === true || v === 'TRUE' || v === 'true';
  if (type === 'j') {
    if (v === '' || v === null || v === undefined) return [];
    try { return JSON.parse(v); } catch (e) { return []; }
  }
  if (v instanceof Date) return Utilities.formatDate(v, TZ, 'yyyy-MM-dd');
  return (v === null || v === undefined) ? '' : String(v);
}

function toCell_(type, v) {
  if (type === 'n') return (v === null || v === undefined || v === '' || isNaN(Number(v))) ? '' : Number(v);
  if (type === 'b') return !!v;
  if (type === 'j') return JSON.stringify(v === null || v === undefined ? [] : v);
  return (v === null || v === undefined) ? '' : String(v);
}

function readTable_(table) {
  const sh = ss_().getSheetByName(table);
  const cols = cols_(table);
  const last = sh.getLastRow();
  if (last < 2) return [];
  const vals = sh.getRange(2, 1, last - 1, cols.length).getValues();
  const out = [];
  vals.forEach(function (row, i) {
    if (row[0] === '' || row[0] === null) return;
    const o = { _row: i + 2 };
    cols.forEach(function (c, k) { o[c[0]] = fromCell_(c[1], row[k]); });
    out.push(o);
  });
  return out;
}

function strip_(rec) {
  const o = {};
  Object.keys(rec).forEach(function (k) { if (k !== '_row') o[k] = rec[k]; });
  return o;
}

/* ---- Đồng bộ: nhận dữ liệu từ app (bản ghi sửa sau thắng) ---- */
function applyOps_(ops) {
  if (ops.length > 500) throw new Error('Tối đa 500 thao tác mỗi lần push');
  const byTable = {};
  ops.forEach(function (op) { (byTable[op.table] = byTable[op.table] || []).push(op.record); });
  const result = { applied: 0, skipped: 0, stale: [], rejected: [] };

  Object.keys(byTable).forEach(function (table) {
    if (!SCHEMA[table]) { result.rejected.push({ table: table, reason: 'Bảng không tồn tại' }); return; }
    const cols = cols_(table);
    const sh = ss_().getSheetByName(table);
    const index = {};
    readTable_(table).forEach(function (r) { index[r.id] = r; });
    const appendRows = [];
    const pending = {};

    byTable[table].forEach(function (rec) {
      if (!rec || !rec.id) { result.rejected.push({ table: table, reason: 'Thiếu id' }); return; }
      const old = index[rec.id];
      const incomingTs = Number(rec.updatedAt) || Date.now();

      if (old && Number(old.updatedAt) > incomingTs) {
        result.stale.push({ table: table, record: strip_(old) });
        return;
      }
      // Thời tiết nhập tay không bị bản tự động ghi đè
      if (table === 'weather_daily' && old && old.source === 'tay' && rec.source === 'auto') {
        result.skipped++; return;
      }

      const merged = Object.assign({}, old ? strip_(old) : {}, rec);
      merged.updatedAt = incomingTs;
      merged.deleted = !!merged.deleted;
      if (table === 'reminders') syncReminderEvent_(merged, old);
      merged.syncedAt = Date.now();
      const row = cols.map(function (c) { return toCell_(c[1], merged[c[0]]); });

      if (old) {
        sh.getRange(old._row, 1, 1, cols.length).setValues([row]);
      } else if (pending[rec.id] !== undefined) {
        appendRows[pending[rec.id]] = row;
      } else {
        pending[rec.id] = appendRows.length;
        appendRows.push(row);
        index[rec.id] = merged;
      }
      result.applied++;
    });

    if (appendRows.length) {
      const start = Math.max(sh.getLastRow(), 1) + 1;
      const need = start + appendRows.length - 1;
      if (need > sh.getMaxRows()) sh.insertRowsAfter(sh.getMaxRows(), Math.max(SPARE_ROWS, need - sh.getMaxRows()));
      sh.getRange(start, 1, appendRows.length, cols.length).setValues(appendRows);
    }
  });
  return result;
}

/* ---- Đồng bộ: gửi cho app những bản ghi mới hơn mốc `since` ---- */
function pull_(since) {
  since = Number(since) || 0;
  const tables = {};
  let cursor = since;
  Object.keys(SCHEMA).forEach(function (t) {
    const rows = readTable_(t).filter(function (r) { return Number(r.syncedAt) > since; }).map(strip_);
    rows.forEach(function (r) { if (r.syncedAt > cursor) cursor = r.syncedAt; });
    tables[t] = rows;
  });
  return { tables: tables, cursor: cursor, version: VERSION };
}

/* ============================ KHO: TỒN & GIÁ BÌNH QUÂN ============================ */

function stockReport_(asOf) {
  const items = {};
  readTable_('items').forEach(function (i) { items[i.id] = i; });
  const moves = readTable_('stock_moves').filter(function (m) {
    return !m.deleted && (!asOf || m.date <= asOf);
  });
  moves.sort(function (a, b) {
    return a.date === b.date ? a.updatedAt - b.updatedAt : (a.date < b.date ? -1 : 1);
  });
  const st = {};
  moves.forEach(function (m) {
    const s = st[m.itemId] = st[m.itemId] || { qty: 0, avg: 0, lastIn: '' };
    const q = Number(m.qty) || 0, c = Number(m.unitCost) || 0;
    if (m.type === 'nhap') {
      s.avg = s.qty <= 0 ? c : (s.qty * s.avg + q * c) / (s.qty + q);
      s.qty += q;
      if (m.date > s.lastIn) s.lastIn = m.date;
    } else if (m.type === 'xuat') {
      s.qty -= q;
    } else if (m.type === 'dieu_chinh') {
      s.qty += q;               // q có thể âm
    }
  });
  return Object.keys(items).filter(function (id) { return !items[id].deleted; }).map(function (id) {
    const s = st[id] || { qty: 0, avg: 0, lastIn: '' };
    const min = Number(items[id].minStock) || 0;
    return {
      itemId: id, name: items[id].name, kind: items[id].kind, unit: items[id].unit,
      qty: round_(s.qty, 3), avgCost: round_(s.avg, 2), value: round_(s.qty * s.avg, 0), lastInDate: s.lastIn,
      status: s.qty <= 0 ? 'het' : (s.qty <= min ? 'sap_het' : 'con')
    };
  });
}

function round_(n, d) { const p = Math.pow(10, d); return Math.round(n * p) / p; }

/* ============================ ẢNH (DRIVE) ============================ */

function folderPath_(parts) {
  let f = DriveApp.getFolderById(props_().getProperty('ROOT_FOLDER_ID'));
  parts.forEach(function (name) {
    const it = f.getFoldersByName(name);
    f = it.hasNext() ? it.next() : f.createFolder(name);
  });
  return f;
}

/** Tệp cùng tên, cùng dung lượng đã có trong thư mục (lần gửi trước bị mất phản hồi). */
function putImage_(folder, bytes, mime, name) {
  const it = folder.getFilesByName(name);
  while (it.hasNext()) {
    const f = it.next();
    if (f.getSize() === bytes.length && !f.isTrashed() &&
        Utilities.base64Encode(f.getBlob().getBytes()) === Utilities.base64Encode(bytes)) return f;
  }
  return folder.createFile(Utilities.newBlob(bytes, mime, name));
}

function uploadImage_(b) {
  if (!b.dataBase64) throw new Error('Thiếu dữ liệu ảnh');
  const date = /^\d{4}-\d{2}-\d{2}$/.test(b.shotDate || '') ? b.shotDate : Utilities.formatDate(new Date(), TZ, 'yyyy-MM-dd');
  const y = date.slice(0, 4), m = date.slice(5, 7);
  const base = String(b.name || ('img_' + Date.now())).replace(/[^\w\-]/g, '_').slice(0, 60);
  const bytes = Utilities.base64Decode(b.dataBase64);
  if (bytes.length > MAX_IMAGE_BYTES) throw new Error('Ảnh quá lớn (' + bytes.length + ' byte), cần nén lại');
  const mime = b.mime || 'image/jpeg';
  const file = putImage_(folderPath_(['images', y, m]), bytes, mime, base + '.jpg');
  let thumbId = '';
  if (b.thumbBase64) {
    const tb = Utilities.base64Decode(b.thumbBase64);
    if (tb.length <= MAX_IMAGE_BYTES) {
      thumbId = putImage_(folderPath_(['images', 'thumbs', y, m]), tb, mime, base + '_t.jpg').getId();
    }
  }
  return { fileId: file.getId(), thumbId: thumbId, size: bytes.length };
}

function insideRoot_(file) {
  const root = props_().getProperty('ROOT_FOLDER_ID');
  let level = [file];
  for (let depth = 0; depth < 6 && level.length; depth++) {
    const next = [];
    for (let i = 0; i < level.length; i++) {
      const it = level[i].getParents();
      while (it.hasNext()) {
        const p = it.next();
        if (p.getId() === root) return true;
        next.push(p);
      }
    }
    level = next;
  }
  return false;
}

function getImage_(b) {
  const file = DriveApp.getFileById(b.fileId);
  if (!insideRoot_(file)) throw new Error('Tệp không thuộc thư mục dữ liệu');
  return { mime: file.getMimeType(), dataBase64: Utilities.base64Encode(file.getBlob().getBytes()) };
}

function deleteImage_(b) {
  const ids = [b.fileId, b.thumbId].filter(String);
  ids.forEach(function (id) {
    const f = DriveApp.getFileById(id);
    if (insideRoot_(f)) f.setTrashed(true);
  });
  return { deleted: ids.length };
}

/* ============================ THỜI TIẾT (OPEN-METEO) ============================ */

function getSetting_(key, def) {
  const rows = readTable_('settings');
  for (let i = 0; i < rows.length; i++) {
    if (rows[i].id === key && !rows[i].deleted && rows[i].value !== '') return rows[i].value;
  }
  return def === undefined ? '' : def;
}

/** mode 'recent' (mặc định): 7 ngày qua + 7 ngày dự báo.
 *  mode 'range': lấy lịch sử từ `from` đến `to` (yyyy-MM-dd, tối đa đến ~5 ngày trước). */
function fetchWeather_(mode, from, to) {
  const lat = getSetting_('lat'), lon = getSetting_('lon');
  if (!lat || !lon) throw new Error('Chưa có tọa độ vườn. Vào Cài đặt bấm "Lấy tọa độ hiện tại".');
  const tail = '&daily=temperature_2m_max,temperature_2m_min,temperature_2m_mean,precipitation_sum&timezone=' + encodeURIComponent(TZ);
  let url;
  if (mode === 'range') {
    if (!from || !to) throw new Error('Thiếu from/to');
    url = 'https://archive-api.open-meteo.com/v1/archive?latitude=' + lat + '&longitude=' + lon +
          '&start_date=' + from + '&end_date=' + to + tail;
  } else {
    url = 'https://api.open-meteo.com/v1/forecast?latitude=' + lat + '&longitude=' + lon + tail +
          '&past_days=7&forecast_days=7';
  }
  const resp = UrlFetchApp.fetch(url, { muteHttpExceptions: true });
  if (resp.getResponseCode() !== 200) throw new Error('Open-Meteo lỗi ' + resp.getResponseCode() + ': ' + resp.getContentText().slice(0, 200));
  const d = JSON.parse(resp.getContentText()).daily;
  const today = Utilities.formatDate(new Date(), TZ, 'yyyy-MM-dd');
  const ops = [];
  d.time.forEach(function (date, i) {
    if (d.temperature_2m_max[i] === null) return;
    ops.push({ table: 'weather_daily', record: {
      id: date, date: date,
      tmin: d.temperature_2m_min[i], tmax: d.temperature_2m_max[i], tmean: d.temperature_2m_mean[i],
      rain: d.precipitation_sum[i], source: 'auto', isForecast: date >= today, updatedAt: Date.now()
    }});
  });
  return applyOps_(ops);
}

/* ============================ SAO LƯU TỰ ĐỘNG LÊN DRIVE ============================ */
function backupNow_() {
  const tables = {};
  Object.keys(SCHEMA).forEach(function (t) { tables[t] = readTable_(t).map(strip_); });
  const payload = JSON.stringify({ app: 'nknn', v: 1, createdAt: Date.now(), tables: tables });
  const folder = folderPath_(['backup']);
  const name = 'backup-' + Utilities.formatDate(new Date(), TZ, 'yyyy-MM-dd') + '.json';
  const it = folder.getFilesByName(name);
  const f = it.hasNext() ? it.next() : folder.createFile(name, '', 'application/json');
  f.setContent(payload);
  const files = [], all = folder.getFiles();
  while (all.hasNext()) files.push(all.next());
  files.sort(function (a, b) { return b.getName().localeCompare(a.getName()); });
  files.slice(30).forEach(function (x) { x.setTrashed(true); });     // giữ 30 bản gần nhất
  return { name: name, id: f.getId(), size: payload.length, count: Math.min(files.length, 30) };
}
function listBackups_() {
  const out = [], it = folderPath_(['backup']).getFiles();
  while (it.hasNext()) { const f = it.next(); out.push({ id: f.getId(), name: f.getName(), size: f.getSize(), updated: f.getLastUpdated().getTime() }); }
  out.sort(function (a, b) { return b.name.localeCompare(a.name); });
  return out;
}
function getBackup_(id) {
  const f = DriveApp.getFileById(id);
  if (!insideRoot_(f)) throw new Error('Tệp không thuộc thư mục dữ liệu');
  return JSON.parse(f.getBlob().getDataAsString());
}
function dailyBackup() {
  try { withLock_(backupNow_); } catch (e) { console.error('dailyBackup: ' + e.message); }
}

/** Trigger hằng sáng */
function dailyJob() {
  try { withLock_(function () { fetchWeather_('recent'); }); }
  catch (e) { console.error('dailyJob: ' + e.message); }
}

function installTriggers() {
  ScriptApp.getProjectTriggers().forEach(function (t) {
    if (t.getHandlerFunction() === 'dailyJob') ScriptApp.deleteTrigger(t);
  });
  ScriptApp.newTrigger('dailyJob').timeBased().everyDays(1).atHour(6).inTimezone(TZ).create();
  ScriptApp.getProjectTriggers().forEach(function (t) { if (t.getHandlerFunction() === 'dailyBackup') ScriptApp.deleteTrigger(t); });
  ScriptApp.newTrigger('dailyBackup').timeBased().everyDays(1).atHour(2).inTimezone(TZ).create();
  Logger.log('Đã cài trigger: thời tiết ~6h sáng, sao lưu Drive ~2h đêm mỗi ngày.');
}


/* ============================ GOOGLE CALENDAR ============================ */

function getCalendar_() {
  const id = props_().getProperty('CAL_ID');
  const cal = id ? CalendarApp.getCalendarById(id) : null;
  return cal || CalendarApp.getDefaultCalendar();
}

function syncReminderEvent_(rec, old) {
  const cal = getCalendar_();
  const evId = rec.calendarEventId || (old && old.calendarEventId) || '';
  let ev = null;
  if (evId) { try { ev = cal.getEventById(evId); } catch (e) { ev = null; } }

  // Kênh nhắc do app đặt (settings.remindChannel): app | calendar | both. Chỉ 'app' thì không tạo sự kiện.
  const channel = String(getSetting_('remindChannel', 'both')).replace(/"/g, '');
  const active = channel !== 'app' && !rec.deleted && rec.status === 'cho' && /^\d{4}-\d{2}-\d{2}$/.test(rec.dueDate || '');
  if (!active) {
    if (ev) { try { ev.deleteEvent(); } catch (e) {} }
    rec.calendarEventId = '';
    return;
  }
  const hh = ('0' + (getSetting_('reminderHour', '6'))).slice(-2);
  const mm = ('0' + (getSetting_('reminderMinute', '30'))).slice(-2);
  const start = Utilities.parseDate(rec.dueDate + ' ' + hh + ':' + mm, TZ, 'yyyy-MM-dd HH:mm');
  const end = new Date(start.getTime() + 30 * 60000);
  const labels = { phun_tiep: 'Phun thuốc đợt tiếp', tuoi: 'Tưới nước' };
  const title = '🌱 ' + (rec.content || labels[rec.type] || 'Nhắc việc vườn');
  const desc = 'Nhật ký nông nghiệp - nhắc việc';

  if (ev) {
    ev.setTitle(title); ev.setTime(start, end); ev.setDescription(desc);
  } else {
    ev = cal.createEvent(title, start, end, { description: desc });
    ev.removeAllReminders();
    REMIND_MINUTES.forEach(function (m) { ev.addPopupReminder(m); });
  }
  rec.calendarEventId = ev.getId();
}

/** Tạo lại sự kiện Lịch cho mọi nhắc nhở đang chờ (khi lỡ xóa lịch) */
function resyncCalendar_() {
  const ops = readTable_('reminders')
    .filter(function (r) { return !r.deleted && (r.status === 'cho' || r.calendarEventId); })
    .map(function (r) { return { table: 'reminders', record: { id: r.id, updatedAt: Date.now() } }; });
  return applyOps_(ops);
}

/* ============================ SETUP ============================ */

function ensureSheet_(ss, table) {
  const cols = cols_(table);
  let sh = ss.getSheetByName(table);
  if (!sh) sh = ss.insertSheet(table);
  const hdr = sh.getLastColumn() ? sh.getRange(1, 1, 1, sh.getLastColumn()).getValues()[0] : [];
  if (hdr.length) {
    cols.forEach(function (c) {          // cột mới thêm sau này: chèn trước 'updatedAt', không làm lệch dữ liệu cũ
      const at = hdr.indexOf('updatedAt');
      if (hdr.indexOf(c[0]) < 0 && at >= 0) { sh.insertColumnBefore(at + 1); hdr.splice(at, 0, c[0]); }
    });
  }
  if (sh.getMaxColumns() < cols.length) sh.insertColumnsAfter(sh.getMaxColumns(), cols.length - sh.getMaxColumns());
  sh.getRange(1, 1, 1, cols.length).setValues([cols.map(function (c) { return c[0]; })])
    .setFontWeight('bold').setBackground('#e6f4ea');
  sh.setFrozenRows(1);
  cols.forEach(function (c, i) {
    if (c[1] === 's' || c[1] === 'j') sh.getRange(2, i + 1, sh.getMaxRows() - 1, 1).setNumberFormat('@');
  });
  return sh;
}

function setup() {
  const p = props_();

  let root;
  if (p.getProperty('ROOT_FOLDER_ID')) {
    root = DriveApp.getFolderById(p.getProperty('ROOT_FOLDER_ID'));
  } else {
    root = DriveApp.createFolder(ROOT_NAME);
    p.setProperty('ROOT_FOLDER_ID', root.getId());
  }

  let ss;
  if (p.getProperty('SHEET_ID')) {
    ss = SpreadsheetApp.openById(p.getProperty('SHEET_ID'));
  } else {
    ss = SpreadsheetApp.create('NhatKyNongNghiep - Du lieu');
    ss.setSpreadsheetTimeZone(TZ);
    DriveApp.getFileById(ss.getId()).moveTo(root);
    p.setProperty('SHEET_ID', ss.getId());
  }
  _ss = ss;
  Object.keys(SCHEMA).forEach(function (t) { ensureSheet_(ss, t); });
  ss.getSheets().forEach(function (s) {
    if (!SCHEMA[s.getName()] && s.getLastRow() <= 1 && ss.getSheets().length > 1) ss.deleteSheet(s);
  });

  if (!p.getProperty('CAL_ID')) {
    const cal = CalendarApp.createCalendar('Nhat ky nong nghiep', { timeZone: TZ });
    p.setProperty('CAL_ID', cal.getId());
  }

  if (!p.getProperty('ACCESS_KEY')) {
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    let k = '';
    for (let i = 0; i < 10; i++) k += chars.charAt(Math.floor(Math.random() * chars.length));
    p.setProperty('ACCESS_KEY', k);
  }

  withLock_(function () {
    if (!readTable_('settings').length) applyOps_(seedSettings_());
    if (!readTable_('stage_guides').length) applyOps_(seedGuides_());
  });

  Logger.log('===== SETUP XONG =====');
  Logger.log('Mã khóa (nhập vào app): ' + p.getProperty('ACCESS_KEY'));
  Logger.log('Google Sheet: ' + ss.getUrl());
  Logger.log('Thư mục Drive: ' + root.getUrl());
  Logger.log('Bước tiếp: chạy installTriggers(), rồi Deploy > Web app.');
}

function showKey() { Logger.log('Mã khóa: ' + props_().getProperty('ACCESS_KEY')); }

function changeAccessKey() {
  if (!NEW_ACCESS_KEY || NEW_ACCESS_KEY.length < 8) throw new Error('Điền NEW_ACCESS_KEY (>= 8 ký tự) ở đầu file rồi chạy lại');
  props_().setProperty('ACCESS_KEY', NEW_ACCESS_KEY);
  Logger.log('Đã đổi mã khóa.');
}

/** In tiêu đề + 3 dòng đầu của mọi tab trong file nhật ký cũ ra Nhật ký thực thi (chỉ ĐỌC, không sửa gì). */
function dumpHeaders() {
  const ss = SpreadsheetApp.openById(SOURCE_SHEET_ID);
  ss.getSheets().forEach(function (sh) {
    const cols = sh.getLastColumn(), rows = Math.min(sh.getLastRow(), 4);
    Logger.log('=== TAB: ' + sh.getName() + ' | ' + Math.max(0, sh.getLastRow() - 1) + ' dòng dữ liệu | ' + cols + ' cột');
    if (!rows || !cols) return;
    sh.getRange(1, 1, rows, cols).getDisplayValues().forEach(function (r, i) {
      Logger.log((i === 0 ? 'HEADER: ' : 'ROW' + i + ': ') + r.map(function (v) { return String(v).replace(/\s+/g, ' ').slice(0, 70); }).join(' | '));
    });
  });
}

function selfTest() {
  const r = withLock_(function () {
    return applyOps_([{ table: 'plots', record: { id: 'selftest', name: 'Lo thu nghiem', areaHa: 1, treeCount: 10, updatedAt: Date.now() } }]);
  });
  const p = withLock_(function () { return pull_(0); });
  Logger.log('push: ' + JSON.stringify(r));
  Logger.log('so lo doc duoc: ' + p.tables.plots.length + ', so stage_guides: ' + p.tables.stage_guides.length);
  withLock_(function () { return applyOps_([{ table: 'plots', record: { id: 'selftest', deleted: true, updatedAt: Date.now() } }]); });
  Logger.log('selfTest OK');
}

/* ============================ DỮ LIỆU MẶC ĐỊNH ============================ */

function seedSettings_() {
  const now = Date.now();
  const kv = {
    farmName: 'Vườn sầu riêng',
    lat: '', lon: '',
    ageYoungMax: '44',        // 0-44 ngày: Non
    ageGrowingMax: '89',      // 45-89: Đang lớn
    ageNearOldMax: '104',     // 90-104: Sắp già
    ageOldMax: '120',         // 105-120: Già (cửa sổ cắt); >120: Quá già
    rainSkipMm: '10',         // mưa >= ngưỡng này thì gợi ý hoãn tưới/phun
    reminderHour: '6', reminderMinute: '30',
    waterIntervalDays: '3'
  };
  return Object.keys(kv).map(function (k) {
    return { table: 'settings', record: { id: k, value: kv[k], updatedAt: now } };
  });
}

/** Gợi ý theo giai đoạn (tham khảo từ Sổ tay VietGAP + Sổ tay thích ứng BĐKH; chủ vườn tùy chỉnh)
 *  anchor: sau_thu_hoach | coi2 | tao_kho_han | xo_nhuy (mốc xổ nhụy/nở hoa). fromDay/toDay: số ngày so với mốc. */
function seedGuides_() {
  const G = [
    ['coi1','sau_thu_hoach',0,7,'Tỉa cành, tạo tán, vệ sinh vườn','Cắt cành không mang quả, cành trong tán, cành sâu bệnh; quét sơn vết cắt.'],
    ['coi1','sau_thu_hoach',7,10,'Bón phân lần 1 nuôi đọt','NPK tỉ lệ 2:1:1 hoặc 2:2:1 (khoảng 2-3 kg/cây) + hữu cơ/Trichoderma; tưới 30-40 lít/cây, 3 ngày/lần, phủ gốc.'],
    ['coi1','sau_thu_hoach',10,35,'Theo dõi đọt non, phòng rầy','Điều khiển đọt ra tập trung; khi vừa búp đọt phun rầy xanh/rầy phấn/bọ trĩ/nhện đỏ theo hoạt chất khuyến cáo, luân phiên thuốc.'],
    ['coi2','coi2',28,35,'Bón phân lần 2 (cơi đọt 2 được 4-5 tuần)','Phân hàm lượng lân và kali cao; tưới cho phân tan.'],
    ['coi2','coi2',0,56,'Bảo vệ đọt non','Theo dõi rầy xanh, rầy phấn, nhện đỏ; mùa mưa chú ý thán thư, cháy lá chết ngọn.'],
    ['lam_bong','coi2',56,63,'Tạo khô hạn (cơi đọt 2 được 8-9 tuần)','Dọn tủ gốc, ngưng tưới, tháo cạn nước vườn; khi đất ráo thì phủ bạt nilon.'],
    ['lam_bong','tao_kho_han',1,1,'Kích mầm hoa','Sau phủ bạt 1 ngày: Paclobutrazol (Dona/Ri6 tham khảo 1.200 ppm, điều chỉnh theo sức cây/thời tiết) + phun lân-kali (MKP, KNO3, 10-60-10) cho lá thành thục.'],
    ['lam_bong','tao_kho_han',20,40,'Nhú hoa - dỡ bạt','Khoảng 20-40 ngày nhú hoa; khi mầm hoa ~0,5 cm dỡ bạt, tưới cách ngày, tăng dần lượng nước.'],
    ['lam_bong','xo_nhuy',-40,-30,'Bón phân trước ra hoa','Phân lân cao tỉ lệ 1:3:2 (tham khảo 100N-300P2O5-200K2O/cây) + hữu cơ.'],
    ['lam_bong','xo_nhuy',-15,-15,'Chặn đọt non','Nếu có đọt non trước xổ nhụy 15 ngày: phun kali cao (VD 7-5-44-TE) để chặn đọt.'],
    ['lam_bong','xo_nhuy',-7,0,'Giảm nước trước nở hoa','Giảm khoảng 2/3 lượng nước mỗi lần tưới (giữ chu kỳ) 1 tuần trước nở; trước xổ nhụy phun Canxi-Bo + Kali để tăng đậu trái; quét bông 17h-22h.'],
    ['nuoi_trai','xo_nhuy',14,14,'Bón phân đậu trái','NPK 2:1:1 (tham khảo 200N-100P2O5-100K2O/cây) + hữu cơ.'],
    ['nuoi_trai','xo_nhuy',14,21,'Tỉa trái lần 1','Tuần 2-3 sau nở hoa: bỏ trái dày đặc, méo, sâu bệnh. Bo 15-20 ngày sau đậu trái hạn chế cháy múi.'],
    ['nuoi_trai','xo_nhuy',21,84,'Hạn chế đọt non nuôi trái','Phun MKP 0-52-34 (50-100 g/10 lít) hoặc KNO3 (150 g/10 lít) 7-10 ngày/lần, tuần 3-12 sau đậu trái.'],
    ['nuoi_trai','xo_nhuy',28,30,'Bón phân kali cao lần 4','NPK 2:1:2 (tham khảo 200N-100P2O5-200K2O/cây).'],
    ['nuoi_trai','xo_nhuy',30,60,'Phòng sâu đục trái, rệp sáp','Áp lực sâu đục trái cao khi trái 1-2 tháng tuổi; kiểm tra chùm trái, chêm gỗ giữa các trái.'],
    ['nuoi_trai','xo_nhuy',56,56,'Tỉa trái lần 2','Tuần 8: tỉa trái phát triển bất thường.'],
    ['nuoi_trai','xo_nhuy',60,60,'Canxi chống sượng cơm','Ca(NO3)2 0,2% khoảng 2 tháng sau đậu trái; 15 ngày sau phun MgSO4 0,2%.'],
    ['nuoi_trai','xo_nhuy',70,70,'Tỉa trái lần 3','Tuần 10: chỉ bỏ trái dị dạng không đặc trưng giống.'],
    ['nuoi_trai','xo_nhuy',75,80,'Bón K2SO4 tăng chất lượng','Dona: 75-80 ngày sau xổ nhụy bón khoảng 0,5 kg K2SO4/cây; KNO3 1% trước thu hoạch 1 tháng.'],
    ['nuoi_trai','xo_nhuy',0,120,'Mùa mưa: thoát nước, kiểm tra xì mủ','Giữ vườn thoát nước tốt; kiểm tra xì mủ thân và thối trái (Phytophthora).'],
    ['cat','xo_nhuy',105,120,'Thu hoạch','Dona 105-120 ngày tùy thời tiết. Kiểm tra thời gian cách ly thuốc; cắt sáng sớm/chiều mát, tránh sau mưa; không để trái chạm đất; sau thu hoạch quay lại Cơi 1.']
  ];
  const now = Date.now();
  return G.map(function (g, i) {
    return { table: 'stage_guides', record: {
      id: 'sg_' + ('0' + (i + 1)).slice(-2), stage: g[0], anchor: g[1], fromDay: g[2], toDay: g[3],
      task: g[4], suggestion: g[5], updatedAt: now
    }};
  });
}


/** Nhắc cập nhật trạng thái ca làm mỗi ngày (chuỗi sự kiện lặp hằng ngày trong Google Calendar) */
function dailyCheck_(b) {
  const cal = getCalendar_(), P = props_(), old = P.getProperty('DAILY_SERIES');
  if (old) { try { const s = cal.getEventSeriesById(old); if (s) s.deleteEventSeries(); } catch (e) {} P.deleteProperty('DAILY_SERIES'); }
  if (!b.on) return { on: false };
  const hh = ('0' + (+b.hour || 0)).slice(-2), mm = ('0' + (+b.minute || 0)).slice(-2);
  const start = Utilities.parseDate(Utilities.formatDate(new Date(), TZ, 'yyyy-MM-dd') + ' ' + hh + ':' + mm, TZ, 'yyyy-MM-dd HH:mm');
  const s = cal.createEventSeries('📝 Cập nhật trạng thái ca làm', start, new Date(start.getTime() + 15 * 60000), CalendarApp.newRecurrence().addDailyRule(), { description: 'Nhật ký nông nghiệp - cập nhật ca Đang làm / Đã làm xong' });
  s.removeAllReminders(); s.addPopupReminder(0);
  P.setProperty('DAILY_SERIES', s.getId());
  return { on: true, time: hh + ':' + mm };
}

/* ============================ CẬP NHẬT ỨNG DỤNG (APK) ============================
 * Thư mục Drive:  NhatKyNongNghiep/APK
 *   - farmdiary(N).apk hoặc apk-release(N).apk : N = số build (versionCode). App lấy file có N lớn nhất.
 *   - changelog.txt      : mỗi bản 1 mục, mới nhất trước:
 *                            ## 2.3.0 (6)
 *                            - Nội dung thay đổi
 * App gửi action 'appUpdate' → nhận { build, apk, changelog, folderUrl }.
 * File APK được đặt "ai có liên kết đều xem được" để app tải trực tiếp. */
function appUpdate_() {
  const root = DriveApp.getFolderById(props_().getProperty('ROOT_FOLDER_ID'));
  const it = root.getFoldersByName('APK');
  const folder = it.hasNext() ? it.next() : root.createFolder('APK');
  let best = null, bestBuild = 0;
  const files = folder.getFiles();
  while (files.hasNext()) {
    const f = files.next();
    const m = /^(?:apk-release|farmdiary)\((\d+)\)\.apk$/i.exec(f.getName());
    if (m && +m[1] > bestBuild) { bestBuild = +m[1]; best = f; }
  }
  let changelog = '';
  const cl = folder.getFilesByName('changelog.txt');
  if (cl.hasNext()) changelog = cl.next().getBlob().getDataAsString('UTF-8');
  if (!best) return { build: 0, changelog: changelog, folderUrl: folder.getUrl() };
  try { best.setSharing(DriveApp.Access.ANYONE_WITH_LINK, DriveApp.Permission.VIEW); } catch (e) {}
  return {
    build: bestBuild,
    name: best.getName(),
    size: best.getSize(),
    apk: 'https://drive.usercontent.google.com/download?id=' + best.getId() + '&export=download&confirm=t',
    changelog: changelog,
    folderUrl: folder.getUrl()
  };
}

/** Chạy tay trong trình soạn: cấp quyền Calendar và tạo lại sự kiện cho nhắc đang chờ. Xem kết quả ở Nhật ký thực thi. */
function runResyncCalendar() {
  const r = withLock_(resyncCalendar_);
  Logger.log('resyncCalendar: ' + JSON.stringify(r));
  const n = readTable_('reminders').filter(function (x) { return !x.deleted && x.status === 'cho'; }).length;
  Logger.log('Nhắc đang chờ: ' + n + ' | kênh: ' + getSetting_('remindChannel', 'both'));
}

/* ---- Nâng cấp cấu trúc Sheet khi đổi phiên bản (vd. thêm cột shifts.status ở 1.15.0).
 * Phải chạy TRƯỚC mọi lần đọc/ghi: bảng được đọc theo vị trí cột. ---- */
function ensureSchema_() {
  const p = props_();
  if (p.getProperty('SCHEMA_VERSION') === VERSION) return;
  withLock_(function () {
    if (p.getProperty('SCHEMA_VERSION') === VERSION) return;
    const ss = ss_();
    Object.keys(SCHEMA).forEach(function (t) { if (ss.getSheetByName(t)) ensureSheet_(ss, t); });
    p.setProperty('SCHEMA_VERSION', VERSION);
  });
}

/** Chạy tay nếu cần: nâng cấp cấu trúc các tab theo lược đồ mới. */
function runEnsureSchema() {
  props_().deleteProperty('SCHEMA_VERSION');
  ensureSchema_();
  Logger.log('Đã cập nhật cấu trúc Sheet theo bản ' + VERSION);
}

/* ============================ DỌN SHEET ============================
 * Chạy tay trong trình soạn. Sao lưu Drive trước, rồi với từng tab dữ liệu:
 *   - xóa dòng trống hẳn và dòng ĐÃ XÓA chỉ còn mã (mọi ô dữ liệu đều trống);
 *   - cắt dòng / cột trống thừa ở cuối, chừa SPARE_ROWS dòng.
 * Dòng đã xóa mà còn nội dung được GIỮ: máy khác cần để biết mà xóa theo. */
function cleanupSheet() {
  ensureSchema_();
  const log = withLock_(function () {
    const bk = backupNow_();
    return ['Đã sao lưu: ' + bk.name].concat(Object.keys(SCHEMA).map(cleanupTable_));
  });
  Logger.log(log.join('\n'));
}

function cleanupTable_(table) {
  const sh = ss_().getSheetByName(table);
  const cols = cols_(table);
  const last = sh.getLastRow();
  const vals = last < 2 ? [] : sh.getRange(2, 1, last - 1, cols.length).getValues();
  const drop = [];
  vals.forEach(function (row, i) { if (isEmptyRow_(cols, row)) drop.push(i + 2); });
  for (let k = drop.length - 1; k >= 0; k--) sh.deleteRow(drop[k]);   // từ dưới lên
  const max = sh.getMaxRows(), keep = Math.max(sh.getLastRow(), 1) + SPARE_ROWS;
  if (max > keep) sh.deleteRows(keep + 1, max - keep);
  const maxC = sh.getMaxColumns(), lastC = Math.max(sh.getLastColumn(), cols.length);
  if (maxC > lastC) sh.deleteColumns(lastC + 1, maxC - lastC);
  return table + ': ' + vals.length + ' dòng, xóa ' + drop.length +
    (drop.length ? ' (dòng ' + drop.join(',') + ')' : '') + ', lưới ' + max + 'x' + maxC +
    ' -> ' + sh.getMaxRows() + 'x' + sh.getMaxColumns();
}

/** Dòng trống hẳn, hoặc đã xóa mà mọi cột dữ liệu đều trống. */
function isEmptyRow_(cols, row) {
  const blank = function (v) { return v === '' || v === null || v === '[]' || v === false; };
  const data = cols.every(function (c, i) {
    return ['id', 'updatedAt', 'syncedAt', 'deleted'].indexOf(c[0]) >= 0 || blank(row[i]);
  });
  const deleted = row[cols.length - 1] === true || row[cols.length - 1] === 'TRUE';
  return data && (deleted || row[0] === '' || row[0] === null);
}
