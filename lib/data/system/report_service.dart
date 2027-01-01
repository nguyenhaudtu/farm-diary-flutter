import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:image/image.dart' as img;

import '../../core/i18n/i18n.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/models/item_image.dart';
import '../../domain/models/money_entry.dart';
import '../../domain/models/photo.dart';
import '../../domain/models/report_doc.dart';
import '../../domain/models/shift.dart';
import '../../domain/services/export_period.dart';
import '../../domain/services/mix_order.dart';
import '../../domain/services/money_rules.dart';
import '../../domain/services/report_pdf.dart';
import '../../domain/services/shift_weather.dart';
import '../local/app_database.dart';
import '../repositories/farm_queries.dart';
import '../repositories/image_repository.dart';

/// Gom dữ liệu một mục (ca làm / phân thuốc / chi phí, công) của một kỳ rồi
/// dựng thành file PDF. Nội dung file luôn bằng tiếng Việt.
/// Không đưa vào: vị trí vườn, mã khóa đồng bộ, địa chỉ Web App.
class ReportService {
  ReportService(this.db, {Future<ByteData> Function(String asset)? loadAsset})
      : _load = loadAsset ?? rootBundle.load;

  final AppDatabase db;
  final Future<ByteData> Function(String asset) _load;

  /// Tổng dung lượng ảnh gốc tối đa trong một lần xuất; quá mức thì các ảnh
  /// cũ hơn dùng ảnh nhỏ để máy không hết bộ nhớ.
  static const maxPhotoBytes = 40 * 1024 * 1024;

  /// Lấy giá trị đầu của stream mà không chờ việc hủy (`stream.first` chờ hủy
  /// xong mới trả, có thể treo khi giao diện đang nghe cùng truy vấn).
  static Future<T> _once<T>(Stream<T> s) {
    final c = Completer<T>();
    late final StreamSubscription<T> sub;
    sub = s.listen((v) {
      if (c.isCompleted) return;
      c.complete(v);
      scheduleMicrotask(sub.cancel);
    }, onError: (Object e, StackTrace st) {
      if (!c.isCompleted) c.completeError(e, st);
    });
    return c.future;
  }

  // ========================================================= Danh sách để chọn

  /// Các ca / mặt hàng của kỳ để tick chọn. Chi phí, công: không có danh sách.
  Future<List<ReportOption>> options({
    required ReportSection section,
    required DateSpan span,
  }) async {
    if (section == ReportSection.money) return const [];
    final q = FarmQueries(db);
    final photos = await _once(q.watchPhotos());
    final pics = <String, int>{};
    for (final p in photos) {
      final id = p.shiftId ?? p.itemId;
      if (id != null) pics[id] = (pics[id] ?? 0) + 1;
    }
    String count(String id) => (pics[id] ?? 0) == 0
        ? 'Không có ảnh'.tr
        : '{0} ảnh'.trf([pics[id]]);

    if (section == ReportSection.shifts) {
      return [
        for (final s in _inSpan(await _once(q.watchShifts()), span).reversed)
          ReportOption(
              s.id,
              s.displayName,
              [_dmy(s.date), s.status.label, count(s.id)].join(' · ')),
      ];
    }
    final items = await _items(span);
    return [
      for (final i in items.list)
        ReportOption(
            i.id,
            i.name,
            [
              i.kind.label,
              if (items.uses[i.id] != null)
                '{0} ca'.trf([items.uses[i.id]!.length]),
              count(i.id),
            ].join(' · ')),
    ];
  }

  static List<Shift> _inSpan(List<Shift> all, DateSpan span) => [
        for (final s in all)
          if (span.contains(s.date)) s,
      ]..sort((a, b) => a.date.compareTo(b.date));

  /// Mặt hàng có dùng trong ca hoặc có phiếu kho trong kỳ (kỳ Tất cả: mọi mặt
  /// hàng đang có), kèm các ca đã dùng.
  Future<({List<ItemRow> list, Map<String, Set<String>> uses})> _items(
      DateSpan span) async {
    final all = await db.select(db.items).get();
    final shifts = {
      for (final s in await (db.select(db.shifts)
            ..where((t) => t.deleted.equals(false)))
          .get())
        if (span.contains(s.date)) s.id,
    };
    final uses = <String, Set<String>>{};
    for (final m in await (db.select(db.shiftItems)
          ..where((t) => t.deleted.equals(false)))
        .get()) {
      if (shifts.contains(m.shiftId)) {
        (uses[m.itemId] ??= {}).add(m.shiftId);
      }
    }
    final moved = {
      for (final m in await (db.select(db.stockMoves)
            ..where((t) => t.deleted.equals(false)))
          .get())
        if (span.contains(m.date)) m.itemId,
    };
    final list = [
      for (final i in all)
        if (uses.containsKey(i.id) ||
            moved.contains(i.id) ||
            (span.unbounded && !i.deleted))
          i,
    ]..sort((a, b) {
        final c = a.kind.index.compareTo(b.kind.index);
        return c != 0
            ? c
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return (list: list, uses: uses);
  }

  // ================================================================= Nội dung

  /// [ids]: các ca / mặt hàng đã chọn; null = tất cả của kỳ.
  Future<ReportDoc> build({
    required ReportSection section,
    required ExportPeriod period,
    required List<MoneySeason> seasons,
    required DateTime now,
    Set<String>? ids,
    bool images = true,
    bool anonymous = false,
  }) async {
    final span = period.span(now, seasons);
    final season = period.season(seasons);
    final names = _Names(anonymous, [
      for (final l in await (db.select(db.labor)
            ..where((t) => t.deleted.equals(false)))
          .get())
        l.worker,
      for (final p in await _once(FarmQueries(db).watchPayments())) p.worker,
    ]);
    final parts = switch (section) {
      ReportSection.shifts => await _shiftParts(span, ids, images, names),
      ReportSection.items => await _itemParts(span, ids, images, names),
      ReportSection.money => await _moneyParts(span, names),
    };
    final end = span.to.isAfter(now) ? now : span.to;
    return ReportDoc(
      section: section,
      periodLabel: _vi(() => span.label.isEmpty
          ? '${_dmy(span.from)} – ${_dmy(span.to)}'
          : span.unbounded
              ? 'Tất cả thời gian'
              : period.span(now, seasons).label),
      createdAt: now,
      fileStem: [
        'farm-diary',
        section.slug,
        if (span.unbounded)
          'tat-ca_${_ymd(now)}'
        else ...[
          if (season != null) ItemImage.slug(season.name),
          '${_ymd(span.from)}-${_ymd(end.isBefore(span.from) ? span.to : end)}',
        ],
      ].join('_'),
      parts: parts,
    );
  }

  /// Nhãn trong file luôn là tiếng Việt dù app đang để tiếng Anh. [f] phải
  /// chạy đồng bộ.
  static T _vi<T>(T Function() f) {
    final old = I18n.lang;
    I18n.lang = AppLang.vi;
    try {
      return f();
    } finally {
      I18n.lang = old;
    }
  }

  Future<List<ReportPhoto>> _photosOf(
      List<Photo> all, bool Function(Photo) mine, _Names names) async {
    final list = [
      for (final p in all)
        if (mine(p)) p,
    ]..sort((a, b) {
        final c = a.date.compareTo(b.date);
        return c != 0 ? c : (a.ts ?? 0).compareTo(b.ts ?? 0);
      });
    return [
      for (final p in list)
        ReportPhoto(
          date: p.date,
          caption: names.scrub(p.tag),
          blobId: p.localPath != null && await _blobSize(p.localPath!) != null
              ? p.localPath
              : null,
        ),
    ];
  }

  // ------------------------------------------------------------------- Ca làm

  Future<List<ReportPart>> _shiftParts(
      DateSpan span, Set<String>? ids, bool images, _Names names) async {
    final q = FarmQueries(db);
    final list = [
      for (final s in _inSpan(await _once(q.watchShifts()), span))
        if (ids == null || ids.contains(s.id)) s,
    ];
    final photos = images ? await _once(q.watchPhotos()) : const <Photo>[];
    final rows = {for (final s in await db.select(db.shifts).get()) s.id: s};
    final items = {for (final i in await db.select(db.items).get()) i.id: i};
    final plots = {
      for (final p in await db.select(db.plots).get()) p.id: p.name,
    };
    final recipes = {
      for (final r in await db.select(db.recipes).get()) r.id: r,
    };
    final weather = {
      for (final w in await (db.select(db.weatherDaily)
            ..where((t) => t.deleted.equals(false)))
          .get())
        _ymd(w.date): w,
    };
    final used = await (db.select(db.shiftItems)
          ..where((t) => t.deleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
        .get();
    final labor = await (db.select(db.labor)
          ..where((t) => t.deleted.equals(false)))
        .get();
    final paid = {
      for (final l in await _once(q.watchLabor()))
        if (l.paid) l.id,
    };
    String txt(String? s) => names.scrub((s ?? '').trim());

    final out = <ReportPart>[];
    for (final s in list) {
      final pics = await _photosOf(photos, (p) => p.shiftId == s.id, names);
      out.add(_vi(() {
        final r = rows[s.id]!;
        final recipe = recipes[r.recipeId];
        final w = weather[_ymd(s.date)];
        final planned = s.status == ShiftStatus.planned;
        final mine = MixOrder.sort(
            [for (final m in used) if (m.shiftId == s.id) m],
            r.mix,
            (m) => m.id);
        final charged = s.series?.deductsStock ?? true;
        final mat = mine.fold(0, (a, m) => a + m.amount);
        final crew = [for (final l in labor) if (l.shiftId == s.id) l];
        final pay = crew.fold(0, (a, l) => a + l.amount);
        final sky = ShiftWeather.effective(s.weather, s.rainMm);
        return ReportPart(
          title: txt(s.displayName),
          subtitle: '${_dmy(s.date)} · ${s.status.label}',
          photos: pics,
          blocks: [
            ReportFacts([
              (
                'Giờ làm',
                [r.startTime, r.endTime]
                    .whereType<String>()
                    .where((t) => t.isNotEmpty)
                    .join(' – ')
              ),
              (
                'Loại việc',
                [for (final c in s.workCodes) WorkType.labelOf(c)].join(', ')
              ),
              (
                'Lô',
                [
                  for (final id in r.plotIds)
                    if (plots[id] != null) plots[id]!,
                ].join(', ')
              ),
              ('Giai đoạn', r.stage?.label ?? ''),
              ('Tưới', (s.waterMin ?? 0) > 0 ? '${s.waterMin} phút' : ''),
              (
                'Thời tiết',
                [
                  if (sky != null) sky.label,
                  if (w?.tmin != null && w?.tmax != null)
                    '${w!.tmin!.round()}–${w.tmax!.round()}°C',
                  if ((s.rainMm ?? 0) > 0) 'mưa ${_qty(s.rainMm!)} mm',
                ].join(' · ')
              ),
            ]),
            if (mine.isNotEmpty) ...[
              ReportTable(
                'Công thức pha, phân thuốc và vật tư',
                const ['STT', 'Tên', '>Lượng', '>Đơn giá (đ)', '>Thành tiền (đ)'],
                [
                  for (final (i, m) in mine.indexed)
                    [
                      '${i + 1}',
                      items[m.itemId]?.name ?? 'Mặt hàng đã xóa',
                      _amount(m.qty, items[m.itemId]?.unit),
                      m.unitCostSnap == null ? '' : _money(m.unitCostSnap!),
                      _money(m.amount),
                    ],
                ],
                flex: const [.8, 3.3, 1.3, 1.3, 1.6],
                total: ['', 'Tổng', '', '', _money(mat)],
                note: charged
                    ? 'Xếp theo thứ tự pha.'
                    : 'Xếp theo thứ tự pha. Ca này dùng phần còn lại của ca trước nên không tính tiền lần nữa.',
              ),
              if (recipe != null)
                ReportFacts([
                  ('Theo công thức', txt(recipe.name)),
                  (
                    'Nước pha',
                    recipe.waterL == null ? '' : '${_qty(recipe.waterL!)} lít'
                  ),
                  ('Cách làm', txt(recipe.method)),
                ]),
            ],
            if (crew.isNotEmpty)
              ReportTable(
                'Công làm',
                const ['Người làm', 'Việc', '>Số công', '>Thành tiền (đ)', 'Trả công'],
                [
                  for (final l in crew)
                    [
                      names.of(l.worker),
                      (l.task ?? '').trim().isEmpty
                          ? ''
                          : txt(WorkType.labelOf(l.task!.trim())),
                      '${_qty(l.units)} ${switch (l.kind) {
                        PayType.gio => 'giờ',
                        PayType.khoan => 'khoán',
                        PayType.ngay => 'công',
                      }}',
                      _money(l.amount),
                      planned
                          ? 'Chưa làm'
                          : paid.contains(l.id)
                              ? 'Đã trả'
                              : 'Chưa trả',
                    ],
                ],
                flex: const [2, 2, 1.2, 1.5, 1.1],
                total: ['Tổng', '', '', _money(pay), ''],
              ),
            if (mine.isNotEmpty || crew.isNotEmpty)
              ReportFacts([
                (
                  planned ? 'Dự kiến chi' : 'Tổng chi của ca',
                  '${_money((charged ? mat : 0) + pay)} đ'
                ),
              ]),
            ReportText('Ghi chú', txt(r.note)),
          ],
        );
      }));
    }
    return out;
  }

  // --------------------------------------------------------------- Phân thuốc

  Future<List<ReportPart>> _itemParts(
      DateSpan span, Set<String>? ids, bool images, _Names names) async {
    final q = FarmQueries(db);
    final found = await _items(span);
    final photos = images ? await _once(q.watchPhotos()) : const <Photo>[];
    final stock = {
      for (final i in await _once(q.watchStockItems())) i.id: i,
    };
    final shifts = {for (final s in await _once(q.watchShifts())) s.id: s};
    final used = await (db.select(db.shiftItems)
          ..where((t) => t.deleted.equals(false)))
        .get();
    final moves = await (db.select(db.stockMoves)
          ..where((t) => t.deleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm.asc(t.date),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
    String txt(String? s) => names.scrub((s ?? '').trim());

    final out = <ReportPart>[];
    for (final i in found.list) {
      if (ids != null && !ids.contains(i.id)) continue;
      final pics = await _photosOf(photos, (p) => p.itemId == i.id, names);
      out.add(_vi(() {
        final st = stock[i.id];
        final mine = [
          for (final m in used)
            if (m.itemId == i.id && (found.uses[i.id] ?? {}).contains(m.shiftId))
              if (shifts[m.shiftId] case final s?) (s, m),
        ]..sort((a, b) => a.$1.date.compareTo(b.$1.date));
        return ReportPart(
          title: i.name,
          subtitle: [
            i.kind.label,
            if ((i.groupName ?? '').isNotEmpty) i.groupName!,
            if (i.deleted) 'đã xóa khỏi kho',
          ].join(' · '),
          photos: pics,
          blocks: [
            ReportFacts([
              ('Thành phần', txt(i.composition)),
              ('Công dụng', txt(i.usage)),
              ('Liều dùng', _dose(i)),
              ('Cách ly', i.phiDays == null ? '' : '${i.phiDays} ngày'),
              if (st != null) ...[
                (
                  'Tồn hiện tại',
                  '${_amount(st.quantity, st.unit)} · ${st.level.label}'
                ),
                (
                  'Giá bình quân',
                  st.avgPrice > 0 ? '${_money(st.avgPrice)} đ / ${st.unit}' : ''
                ),
                (
                  'Giá trị tồn',
                  st.stockValue > 0 ? '${_money(st.stockValue)} đ' : ''
                ),
              ],
            ]),
            ReportText('Ghi chú', txt(i.note)),
            ReportTable(
              'Các ca đã dùng trong kỳ',
              const ['Ngày', 'Ca làm', 'Trạng thái', '>Lượng', '>Thành tiền (đ)'],
              [
                for (final (s, m) in mine)
                  [
                    _dmy(s.date),
                    txt(s.displayName),
                    s.status.label,
                    _amount(m.qty, i.unit),
                    _money(m.amount),
                  ],
              ],
              flex: const [1.2, 3.2, 1.2, 1.2, 1.4],
              empty: 'Không dùng trong kỳ này.',
            ),
            ReportTable(
              'Nhập, xuất, kiểm kê trong kỳ',
              const ['Ngày', 'Phiếu', '>Lượng', '>Đơn giá (đ)', '>Thành tiền (đ)', 'Ghi chú'],
              [
                for (final m in moves)
                  if (m.itemId == i.id && span.contains(m.date))
                    [
                      _dmy(m.date),
                      m.type.label,
                      _amount(m.qty, i.unit),
                      m.unitCost == null ? '' : _money(m.unitCost!),
                      m.unitCost == null ? '' : _money(m.qty * m.unitCost!),
                      [
                        if (StockSource.isShift(m.source) &&
                            txt(m.note).isEmpty)
                          'Theo ca',
                        if (m.source == StockSource.tonDau) 'Tồn đầu kỳ',
                        if (txt(m.note).isNotEmpty) txt(m.note),
                      ].join(' · '),
                    ],
              ],
              flex: const [1.2, 1.1, 1.2, 1.3, 1.4, 2],
              note: 'Kiểm kê: lượng là phần chênh so với sổ sách, có thể âm.',
              empty: 'Không có phiếu nào trong kỳ này.',
            ),
          ],
        );
      }));
    }
    return out;
  }

  // ------------------------------------------------------------ Chi phí, công

  Future<List<ReportPart>> _moneyParts(DateSpan span, _Names names) async {
    final q = FarmQueries(db);
    final labor = await _once(q.watchLabor());
    final payments = await _once(q.watchPayments());
    final expenses = await _once(q.watchExpenses());
    final used = await _once(q.watchCostFacts());
    final buys = await _once(q.watchPurchaseFacts());
    final sum = CostStats.of(facts: [
      for (final f in used)
        if (f.bucket == CostBucket.labor) f,
      ...buys,
    ], expenses: expenses, span: span);
    final spent = CostStats.of(facts: used, expenses: const [], span: span);
    String txt(String? s) => names.scrub((s ?? '').trim());
    List<T> pick<T>(Iterable<T> all, DateTime Function(T) day) => [
          for (final x in all)
            if (span.contains(day(x))) x,
        ]..sort((a, b) => day(a).compareTo(day(b)));

    return [
      _vi(() {
        final bought = pick(buys, (f) => f.date);
        final other = pick(expenses, (e) => e.date);
        final crew = pick(labor, (l) => l.date);
        final pays = pick(payments, (p) => p.date);
        final people =
            LaborLedger.byWorker(labor: labor, payments: payments, span: span);
        return ReportPart(
          title: 'Chi phí, công',
          subtitle: span.unbounded
              ? 'Tất cả thời gian'
              : 'Từ ${_dmy(span.from)}'
                  '${span.to.year > span.from.year + 5 ? '' : ' đến ${_dmy(span.to)}'}',
          blocks: [
            ReportTable(
              'Tổng chi trong kỳ',
              const ['Khoản', '>Số tiền (đ)'],
              [
                ['Mua phân thuốc', _money(sum.drug)],
                ['Mua vật tư', _money(sum.supply)],
                ['Công làm (${_qty(sum.laborUnits)} công)', _money(sum.labor)],
                ['Chi phí khác', _money(sum.other)],
              ],
              flex: const [3, 1.5],
              total: ['Tổng', _money(sum.total)],
              note: 'Phân thuốc, vật tư tính theo tiền đã mua. Phần đã dùng trong '
                  'các ca của kỳ này là ${_money(spent.drug + spent.supply)} đ.',
            ),
            ReportTable(
              'Chi phí khác',
              const ['Ngày', 'Loại', 'Nội dung', '>Số tiền (đ)'],
              [
                for (final e in other)
                  [
                    _dmy(e.date),
                    e.category,
                    [
                      for (final t in {txt(e.name), txt(e.note)})
                        if (t.isNotEmpty && t != e.category) t,
                    ].join(' · '),
                    _money(e.amount),
                  ],
              ],
              flex: const [1.2, 1.4, 3.2, 1.5],
              total: ['Tổng', '', '', _money(sum.other)],
            ),
            ReportTable(
              'Mua phân thuốc, vật tư',
              const ['Ngày', 'Loại', 'Tên', '>Lượng', '>Số tiền (đ)'],
              [
                for (final f in bought)
                  [
                    _dmy(f.date),
                    f.bucket == CostBucket.drug ? 'Phân thuốc' : 'Vật tư',
                    f.name,
                    _amount(f.qty, f.unit),
                    _money(f.amount),
                  ],
              ],
              flex: const [1.2, 1.2, 3, 1.2, 1.5],
              total: ['Tổng', '', '', '', _money(sum.drug + sum.supply)],
            ),
            ReportTable(
              'Công nợ từng người',
              const ['Người làm', '>Lần làm', '>Tiền công (đ)', '>Đã trả (đ)', '>Còn nợ (đ)'],
              [
                for (final w in people)
                  [
                    names.of(w.worker),
                    '${w.count}',
                    _money(w.earned),
                    _money(w.paid),
                    _money(w.owed),
                  ],
              ],
              flex: const [2.2, 1, 1.5, 1.5, 1.5],
              total: [
                'Tổng',
                '${people.fold(0, (a, w) => a + w.count)}',
                _money(people.fold(0, (a, w) => a + w.earned)),
                _money(people.fold(0, (a, w) => a + w.paid)),
                _money(people.fold(0, (a, w) => a + w.owed)),
              ],
              note: 'Tiền công, đã trả: trong kỳ. Còn nợ: tính tới ngày xuất.',
            ),
            ReportTable(
              'Công làm theo ngày',
              const ['Ngày', 'Người làm', 'Việc', '>Số công', '>Tiền công (đ)', 'Trả công'],
              [
                for (final l in crew)
                  [
                    _dmy(l.date),
                    names.of(l.worker),
                    txt(l.work),
                    _qty(l.units),
                    _money(l.amount),
                    l.paid ? 'Đã trả' : 'Chưa trả',
                  ],
              ],
              flex: const [1.2, 1.7, 2.2, .9, 1.4, 1],
              total: ['Tổng', '', '', '', _money(sum.labor), ''],
            ),
            ReportTable(
              'Các lần trả công',
              const ['Ngày', 'Người làm', '>Số tiền (đ)', 'Ghi chú'],
              [
                for (final p in pays)
                  [_dmy(p.date), names.of(p.worker), _money(p.amount), txt(p.note)],
              ],
              flex: const [1.2, 2, 1.5, 2.6],
              total: [
                'Tổng',
                '',
                _money(pays.fold(0, (a, p) => a + p.amount)),
                '',
              ],
            ),
          ],
        );
      }),
    ];
  }

  // ====================================================================== File

  /// Cỡ ảnh gốc trên máy (0 nếu chỉ còn ảnh nhỏ); null = không có ảnh.
  Future<int?> _blobSize(String id) async {
    final r = await db.customSelect(
        'SELECT length("full") AS n FROM image_blobs WHERE id = ?',
        variables: [Variable.withString(id)]).getSingleOrNull();
    return r == null ? null : r.read<int?>('n') ?? 0;
  }

  /// Ảnh sẽ xuất còn thiếu ảnh gốc trên máy (chưa tải về, hoặc đã xóa ảnh gốc
  /// để giải phóng bộ nhớ): khoảng ngày cần tải từ Drive, null nếu đủ.
  Future<(DateTime, DateTime)?> missingRange(ReportDoc r) async {
    DateTime? a, b;
    for (final p in r.photos) {
      if (p.blobId != null && (await _blobSize(p.blobId!) ?? 0) > 0) continue;
      if (a == null || p.date.isBefore(a)) a = p.date;
      if (b == null || p.date.isAfter(b)) b = p.date;
    }
    return a == null || b == null
        ? null
        : (a, DateTime(b.year, b.month, b.day + 1));
  }

  /// Dựng file PDF.
  Future<ExportFile> file(ReportDoc r) async {
    final repo = ImageRepository(db);
    // Quá dung lượng: ảnh mới được ưu tiên dùng ảnh gốc.
    var budget = maxPhotoBytes;
    final small = <String>{};
    final order = r.photos.toList()..sort((a, b) => b.date.compareTo(a.date));
    for (final p in order) {
      if (p.blobId == null) continue;
      budget -= await _blobSize(p.blobId!) ?? 0;
      if (budget < 0) small.add(p.blobId!);
    }
    final bytes = await ReportPdf.build(
      r,
      regular: await _load('assets/fonts/Roboto-Regular.ttf'),
      bold: await _load('assets/fonts/Roboto-Bold.ttf'),
      image: (p) async {
        final id = p.blobId;
        if (id == null) return null;
        var b = small.contains(id) ? null : await repo.full(id);
        if (b == null || b.isEmpty) b = await repo.thumb(id);
        if (b == null || b.isEmpty) return null;
        return _jpeg(b);
      },
    );
    return ExportFile('${r.fileStem}.pdf', 'application/pdf', bytes);
  }

  /// Ảnh PNG / WebP từ Drive đổi sang JPEG; ảnh hỏng thì bỏ.
  static Uint8List? _jpeg(Uint8List b) {
    try {
      if (img.JpegDecoder().startDecode(b) != null) return b;
      final x = img.decodeImage(b);
      return x == null ? null : img.encodeJpg(x, quality: 78);
    } on Object {
      return null;
    }
  }

  // ================================================================= Định dạng

  static String _dose(ItemRow i) {
    if (i.doseQty == null) return '';
    final w = i.waterL;
    return '${_qty(i.doseQty!)} ${i.doseUnit ?? i.unit}'
        '${w == null ? '' : ' / ${_qty(w)} lít nước'}';
  }

  static String _amount(num v, String? unit) => '${_qty(v)} ${unit ?? ''}'.trim();

  /// Số kiểu Việt: 1.250.000 và 1,5.
  static String _qty(num v) {
    final r = (v * 100).round() / 100;
    if (r == r.roundToDouble()) return _money(r);
    final s = r.abs().toString().split('.');
    return '${r < 0 ? '-' : ''}${_money(int.parse(s[0]))},${s[1]}';
  }

  static String _money(num v) {
    final n = v.round();
    return (n < 0 ? '-' : '') +
        '${n.abs()}'.replaceAllMapped(
            RegExp(r'(\d)(?=(\d{3})+$)'), (m) => '${m[1]}.');
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
  static String _dmy(DateTime d) => '${_two(d.day)}/${_two(d.month)}/${d.year}';
  static String _ymd(DateTime d) => '${d.year}${_two(d.month)}${_two(d.day)}';
}

/// Thay tên người làm bằng "Người 1", "Người 2"… kể cả trong ghi chú.
class _Names {
  _Names(this.on, Iterable<String> workers) {
    if (!on) return;
    final all = {for (final w in workers) w.trim()}..remove('');
    for (final (i, w) in (all.toList()..sort()).indexed) {
      _map[w.toLowerCase()] = 'Người ${i + 1}';
    }
    if (_map.isEmpty) return;
    // Tên dài trước để "Anh Tư Lớn" không bị thay dở thành "Anh Tư".
    final keys = _map.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    _re = RegExp(
        '(?<![\\p{L}\\p{N}])(?:${keys.map(RegExp.escape).join('|')})(?![\\p{L}\\p{N}])',
        unicode: true,
        caseSensitive: false);
  }

  final bool on;
  final _map = <String, String>{};
  RegExp? _re;

  String of(String w) => _map[w.trim().toLowerCase()] ?? w;

  String scrub(String s) {
    final re = _re;
    if (re == null || s.isEmpty) return s;
    return s.replaceAllMapped(re, (m) => _map[m[0]!.toLowerCase()] ?? m[0]!);
  }
}
