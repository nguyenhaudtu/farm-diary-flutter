import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:image/image.dart' as img;

import '../../domain/models/export_report.dart';
import '../../domain/models/farm_enums.dart';
import '../../domain/models/item_image.dart';
import '../../domain/models/money_entry.dart';
import '../../domain/models/photo.dart';
import '../../domain/models/shift.dart';
import '../../domain/services/day.dart';
import '../../domain/services/export_period.dart';
import '../../domain/services/mix_order.dart';
import '../../domain/services/money_rules.dart';
import '../../domain/services/plot_rows.dart';
import '../../domain/services/report_files.dart';
import '../local/app_database.dart';
import '../repositories/farm_queries.dart';
import '../repositories/image_repository.dart';
import '../repositories/recipe_repository.dart';

const _m = ExportType.money;
const _n = ExportType.number;
const _d = ExportType.date;

/// Gom toàn bộ dữ liệu của một kỳ thành báo cáo để đưa cho AI phân tích.
/// Tên bảng, tên cột luôn bằng tiếng Việt (dữ liệu ghi bằng tiếng Việt).
/// Không đưa vào: vị trí vườn, mã khóa đồng bộ, địa chỉ Web App.
class ReportService {
  ReportService(this.db);

  final AppDatabase db;

  /// Tổng dung lượng ảnh gốc tối đa trong một lần xuất; quá mức thì các ảnh
  /// cũ hơn dùng ảnh nhỏ để máy không hết bộ nhớ.
  static const maxPhotoBytes = 60 * 1024 * 1024;

  /// Mỗi file PDF không quá cỡ này (quá thì tách phần 2, 3…).
  static const maxPdfBytes = 30 * 1024 * 1024;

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

  Future<List<T>> _rows<T>(Selectable<T> q) => q.get();

  Future<ExportReport> build({
    required ExportPeriod period,
    required List<MoneySeason> seasons,
    required DateTime now,
    int trees = 0,
    bool images = true,
    bool anonymous = false,
  }) async {
    final span = period.span(now, seasons);
    final prev = period.previous(now, seasons);
    final season = period.season(seasons);
    final openEnd = Day.diff(now, span.to) > 3000;

    final q = FarmQueries(db);
    final shifts = await _once(q.watchShifts());
    final labor = await _once(q.watchLabor());
    final payments = await _once(q.watchPayments());
    final expenses = await _once(q.watchExpenses());
    final used = await _once(q.watchCostFacts());
    final bought = [
      for (final f in used)
        if (f.bucket == CostBucket.labor) f,
      ...await _once(q.watchPurchaseFacts()),
    ];
    final harvest = await _once(q.watchHarvest());
    final stock = await _once(q.watchStockItems());
    final photos = images ? await _once(q.watchPhotos()) : const <Photo>[];

    final shiftRows = {
      for (final s in await _rows(
          db.select(db.shifts)..where((t) => t.deleted.equals(false))))
        s.id: s,
    };
    final shiftItems = await _rows(db.select(db.shiftItems)
      ..where((t) => t.deleted.equals(false))
      ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]));
    final laborRows = await _rows(
        db.select(db.labor)..where((t) => t.deleted.equals(false)));
    // Gồm cả mặt hàng đã xóa: ca, phiếu cũ vẫn cần tên.
    final items = {for (final i in await _rows(db.select(db.items))) i.id: i};
    final plots = await _rows(
        db.select(db.plots)..where((t) => t.deleted.equals(false)));
    final plotNames = {
      for (final p in await _rows(db.select(db.plots))) p.id: p.name,
    };
    final treeGroups = await _rows(
        db.select(db.plotTreeGroups)..where((t) => t.deleted.equals(false)));
    final seasonRows = await _rows(db.select(db.seasons)
      ..where((t) => t.deleted.equals(false))
      ..orderBy([(t) => OrderingTerm.desc(t.startDate)]));
    final seasonNames = {for (final s in seasonRows) s.id: s.name};
    final cycles = await _rows(db.select(db.cycles)
      ..where((t) => t.deleted.equals(false))
      ..orderBy([(t) => OrderingTerm.desc(t.bloomStartDate)]));
    final moves = await _rows(db.select(db.stockMoves)
      ..where((t) => t.deleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm.asc(t.date),
        (t) => OrderingTerm.asc(t.createdAt),
      ]));
    final weather = await _rows(db.select(db.weatherDaily)
      ..where((t) => t.deleted.equals(false))
      ..orderBy([(t) => OrderingTerm.asc(t.date)]));
    final recipes = await _rows(
        db.select(db.recipes)..where((t) => t.deleted.equals(false)));

    final names = _Names(anonymous, [
      for (final l in laborRows) l.worker,
      for (final p in payments) p.worker,
    ]);
    String txt(String? s) => names.scrub((s ?? '').trim());

    // ------------------------------------------------ dữ liệu trong kỳ
    final inShifts = [
      for (final s in shifts.reversed)
        if (span.contains(s.date)) s,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final inIds = {for (final s in inShifts) s.id};
    final shiftOf = {for (final s in shifts) s.id: s};
    final paidIds = {for (final l in labor) if (l.paid) l.id};
    // Mặt hàng đã tính tiền ở từng ca (ca Chưa làm, ca chỉ dùng phần còn lại
    // thì không có).
    final counted = {
      for (final f in used)
        if (f.itemId.isNotEmpty) '${f.shiftId}|${f.itemId}',
    };
    final inMoves = [for (final m in moves) if (span.contains(m.date)) m];
    bool inHarvest(HarvestBatchView b, DateSpan s, String? seasonId) =>
        seasonId == null ? s.contains(b.date) : b.seasonId == seasonId;
    final inBatches = [
      for (final b in harvest.reversed)
        if (inHarvest(b, span, season?.id)) b,
    ];
    final inWeather = [for (final w in weather) if (span.contains(w.date)) w];

    final overview = _overview(
      span: span,
      prev: prev,
      used: used,
      bought: bought,
      expenses: expenses,
      shifts: shifts,
      labor: labor,
      payments: payments,
      weather: weather,
      trees: trees,
      batches: inBatches,
      prevBatches: prev == null
          ? const []
          : [
              for (final b in harvest)
                if (inHarvest(
                    b,
                    prev,
                    season == null
                        ? null
                        : seasons[period.back.clamp(0, seasons.length - 1) + 1]
                            .id))
                  b,
            ],
    );

    final sheets = <ExportSheet>[
      overview,
      _months(span, used, bought, expenses, harvest),
      ExportSheet(
        name: 'Lô vườn',
        columns: const [
          ExportColumn('Lô'),
          ExportColumn('Diện tích (ha)', _n),
          ExportColumn('Số cây', _n),
          ExportColumn('Năm trồng'),
          ExportColumn('Ghi chú'),
        ],
        rows: [
          for (final p in plots)
            [
              p.name,
              p.areaHa,
              p.treeCount,
              _planted(p, treeGroups),
              txt(p.note),
            ],
        ],
      ),
      ExportSheet(
        name: 'Vụ và chu kỳ',
        note: 'Tuổi trái tính từ ngày xổ nhụy đến ngày xuất.',
        columns: const [
          ExportColumn('Loại'),
          ExportColumn('Tên / lô'),
          ExportColumn('Vụ'),
          ExportColumn('Bắt đầu / ra hoa', _d),
          ExportColumn('Kết thúc', _d),
          ExportColumn('Xổ nhụy', _d),
          ExportColumn('Tuổi trái (ngày)', _n),
          ExportColumn('Ghi chú'),
        ],
        rows: [
          for (final s in seasonRows)
            [
              'Vụ',
              s.name,
              s.name,
              s.startDate,
              s.endDate,
              null,
              null,
              txt(s.note),
            ],
          for (final c in cycles)
            [
              'Chu kỳ ra hoa',
              plotNames[c.plotId] ?? 'Cả vườn',
              seasonNames[c.seasonId],
              c.bloomStartDate,
              null,
              c.pollinationDate,
              c.pollinationDate == null || c.pollinationDate!.isAfter(now)
                  ? null
                  : Day.diff(c.pollinationDate!, now),
              txt(c.note),
            ],
        ],
      ),
      ExportSheet(
        name: 'Ca làm',
        columns: const [
          ExportColumn('Mã ca'),
          ExportColumn('Ngày', _d),
          ExportColumn('Tên ca'),
          ExportColumn('Trạng thái'),
          ExportColumn('Loại việc'),
          ExportColumn('Lô'),
          ExportColumn('Giai đoạn'),
          ExportColumn('Giờ'),
          ExportColumn('Tưới (phút)', _n),
          ExportColumn('Thời tiết'),
          ExportColumn('Mưa (mm)', _n),
          ExportColumn('Tiền phân thuốc, vật tư (đ)', _m),
          ExportColumn('Tiền công (đ)', _m),
          ExportColumn('Tổng (đ)', _m),
          ExportColumn('Ghi chú'),
        ],
        rows: [
          for (final (i, s) in inShifts.indexed)
            _shiftRow(i, s, shiftRows[s.id], plotNames, txt),
        ],
      ),
    ];
    final code = {for (final (i, s) in inShifts.indexed) s.id: _shiftCode(i)};

    sheets.add(ExportSheet(
      name: 'Phân thuốc theo ca',
      note: 'Xếp theo thứ tự pha. "Tính tiền" là Không với ca chưa làm và ca chỉ '
          'dùng phần còn lại của ca trước.',
      columns: const [
        ExportColumn('Mã ca'),
        ExportColumn('Ngày', _d),
        ExportColumn('Loại'),
        ExportColumn('Nhóm'),
        ExportColumn('Tên'),
        ExportColumn('Lượng', _n),
        ExportColumn('Đơn vị'),
        ExportColumn('Đơn giá (đ)', _m),
        ExportColumn('Thành tiền (đ)', _m),
        ExportColumn('Tính tiền'),
      ],
      rows: [
        for (final s in inShifts)
          for (final m in MixOrder.sort(
              [for (final x in shiftItems) if (x.shiftId == s.id) x],
              shiftRows[s.id]?.mix,
              (x) => x.id))
            [
              code[s.id],
              s.date,
              items[m.itemId]?.kind.label,
              items[m.itemId]?.groupName,
              items[m.itemId]?.name ?? 'Mặt hàng đã xóa',
              m.qty,
              items[m.itemId]?.unit,
              m.unitCostSnap?.round(),
              m.amount,
              counted.contains('${s.id}|${m.itemId}') ? 'Có' : 'Không',
            ],
      ],
    ));

    sheets.add(ExportSheet(
      name: 'Công làm',
      columns: const [
        ExportColumn('Mã ca'),
        ExportColumn('Ngày', _d),
        ExportColumn('Người làm'),
        ExportColumn('Việc'),
        ExportColumn('Kiểu công'),
        ExportColumn('Số công', _n),
        ExportColumn('Đơn giá (đ)', _m),
        ExportColumn('Thành tiền (đ)', _m),
        ExportColumn('Đã trả'),
        ExportColumn('Ghi chú'),
      ],
      rows: [
        for (final s in inShifts)
          for (final l in laborRows)
            if (l.shiftId == s.id)
              [
                code[s.id],
                s.date,
                names.of(l.worker),
                (l.task ?? '').trim().isEmpty
                    ? s.workType
                    : txt(WorkType.labelOf(l.task!.trim())),
                l.kind.label,
                l.units,
                l.unitPrice,
                l.amount,
                s.status == ShiftStatus.planned
                    ? 'Ca chưa làm'
                    : paidIds.contains(l.id)
                        ? 'Đã trả'
                        : 'Chưa trả',
                txt(l.note),
              ],
      ],
    ));

    sheets
      ..add(ExportSheet(
        name: 'Trả công',
        columns: const [
          ExportColumn('Ngày', _d),
          ExportColumn('Người làm'),
          ExportColumn('Số tiền (đ)', _m),
          ExportColumn('Trong đó trả nợ cũ (đ)', _m),
          ExportColumn('Ghi chú'),
        ],
        rows: [
          for (final p in payments.reversed)
            if (span.contains(p.date))
              [p.date, names.of(p.worker), p.amount, p.debt, txt(p.note)],
        ],
      ))
      ..add(ExportSheet(
        name: 'Công nợ theo người',
        note: 'Còn nợ tính trên tất cả thời gian, tại ngày xuất.',
        columns: const [
          ExportColumn('Người làm'),
          ExportColumn('Số lần làm trong kỳ', _n),
          ExportColumn('Tiền công trong kỳ (đ)', _m),
          ExportColumn('Đã trả trong kỳ (đ)', _m),
          ExportColumn('Còn nợ (đ)', _m),
        ],
        rows: [
          for (final w in LaborLedger.byWorker(
              labor: labor, payments: payments, span: span))
            [names.of(w.worker), w.count, w.earned, w.paid, w.owed],
        ],
      ))
      ..add(ExportSheet(
        name: 'Phiếu kho',
        note: 'Kiểm kê: lượng là phần chênh so với sổ sách, có thể âm.',
        columns: const [
          ExportColumn('Ngày', _d),
          ExportColumn('Phiếu'),
          ExportColumn('Loại'),
          ExportColumn('Tên'),
          ExportColumn('Lượng', _n),
          ExportColumn('Đơn vị'),
          ExportColumn('Đơn giá (đ)', _m),
          ExportColumn('Thành tiền (đ)', _m),
          ExportColumn('Nguồn'),
          ExportColumn('Ghi chú'),
        ],
        rows: [
          for (final m in inMoves)
            [
              m.date,
              m.type.label,
              items[m.itemId]?.kind.label,
              items[m.itemId]?.name ?? 'Mặt hàng đã xóa',
              m.qty,
              items[m.itemId]?.unit,
              m.unitCost?.round(),
              m.unitCost == null ? null : (m.qty * m.unitCost!).round(),
              _source(m.source, code, shiftOf),
              txt(m.note),
            ],
        ],
      ))
      ..add(ExportSheet(
        name: 'Tồn kho hiện tại',
        note: 'Tính tại ngày xuất. Giá là bình quân gia quyền.',
        columns: const [
          ExportColumn('Loại'),
          ExportColumn('Nhóm'),
          ExportColumn('Tên'),
          ExportColumn('Tồn', _n),
          ExportColumn('Đơn vị'),
          ExportColumn('Giá bình quân (đ)', _m),
          ExportColumn('Giá trị tồn (đ)', _m),
          ExportColumn('Dự kiến dùng', _n),
          ExportColumn('Mức báo sắp hết', _n),
          ExportColumn('Tình trạng'),
          ExportColumn('Nhập gần nhất', _d),
          ExportColumn('Thành phần'),
          ExportColumn('Công dụng'),
          ExportColumn('Liều dùng'),
          ExportColumn('Cách ly (ngày)', _n),
          ExportColumn('Ghi chú'),
        ],
        rows: [
          for (final i in stock)
            [
              i.kind.label,
              i.group,
              i.name,
              i.quantity,
              i.unit,
              i.avgPrice,
              i.stockValue,
              i.plannedQty,
              i.lowThreshold,
              i.level.label,
              i.lastInDate,
              txt(items[i.id]?.composition),
              txt(items[i.id]?.usage),
              _dose(items[i.id]),
              items[i.id]?.phiDays,
              txt(items[i.id]?.note),
            ],
        ],
      ))
      ..add(ExportSheet(
        name: 'Chi phí khác',
        columns: const [
          ExportColumn('Ngày', _d),
          ExportColumn('Loại'),
          ExportColumn('Tên'),
          ExportColumn('Số tiền (đ)', _m),
          ExportColumn('Ghi chú'),
        ],
        rows: [
          for (final e in expenses.reversed)
            if (span.contains(e.date))
              [e.date, e.category, txt(e.name), e.amount, txt(e.note)],
        ],
      ))
      ..add(ExportSheet(
        name: 'Thu hoạch',
        columns: const [
          ExportColumn('Đợt', _n),
          ExportColumn('Ngày', _d),
          ExportColumn('Vụ'),
          ExportColumn('Hạng'),
          ExportColumn('Sản lượng (kg)', _n),
          ExportColumn('Đơn giá (đ/kg)', _m),
          ExportColumn('Thành tiền (đ)', _m),
          ExportColumn('Ghi chú'),
        ],
        rows: [
          for (final b in inBatches)
            for (final g in b.grades)
              [
                b.batchNo,
                b.date,
                seasonNames[b.seasonId],
                g.grade.label,
                g.kg,
                g.pricePerKg,
                g.revenue,
                txt(b.note),
              ],
        ],
      ))
      ..add(ExportSheet(
        name: 'Thời tiết',
        columns: const [
          ExportColumn('Ngày', _d),
          ExportColumn('Thấp nhất (°C)', _n),
          ExportColumn('Cao nhất (°C)', _n),
          ExportColumn('Trung bình (°C)', _n),
          ExportColumn('Mưa (mm)', _n),
          ExportColumn('Loại'),
        ],
        rows: [
          for (final w in inWeather)
            [
              w.date,
              w.tmin,
              w.tmax,
              w.tmean,
              w.rain,
              w.isForecast ? 'Dự báo' : 'Đã ghi nhận',
            ],
        ],
      ))
      ..add(ExportSheet(
        name: 'Công thức pha',
        note: 'Toàn bộ công thức đã lưu, không theo kỳ.',
        columns: const [
          ExportColumn('Tên'),
          ExportColumn('Loại'),
          ExportColumn('Giai đoạn'),
          ExportColumn('Thành phần (theo thứ tự pha)'),
          ExportColumn('Nước (lít)', _n),
          ExportColumn('Cách làm'),
          ExportColumn('Ghi chú'),
        ],
        rows: [
          for (final r in recipes)
            [
              r.name,
              r.kind.label,
              r.stage?.label,
              [
                for (final l in RecipeLine.listFrom(r.lines))
                  '${items[l.itemId]?.name ?? 'Mặt hàng đã xóa'} '
                      '${_qty(l.qty)} ${items[l.itemId]?.unit ?? ''}'
                      .trim(),
              ].join('; '),
              r.waterL,
              txt(r.method),
              txt(r.note),
            ],
        ],
      ));

    // ------------------------------------------------------------- ảnh
    // Ảnh ca trong kỳ + ảnh của mặt hàng có dùng / có phiếu kho trong kỳ.
    final touched = {
      for (final m in shiftItems)
        if (inIds.contains(m.shiftId)) m.itemId,
      for (final m in inMoves) m.itemId,
    };
    final list = [
      for (final p in photos)
        if (p.shiftId != null
            ? inIds.contains(p.shiftId)
            : span.unbounded || touched.contains(p.itemId))
          p,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final out = <ExportPhoto>[];
    final photoRows = <List<Object?>>[];
    for (final (i, p) in list.indexed) {
      final c = 'A${(i + 1).toString().padLeft(3, '0')}';
      final has = p.localPath != null && await _hasBlob(p.localPath!);
      out.add(ExportPhoto(
        code: c,
        date: p.date,
        caption: txt([p.label, if (p.tag.isNotEmpty) p.tag].join(' · ')),
        blobId: has ? p.localPath : null,
      ));
      photoRows.add([
        c,
        p.date,
        p.source.label,
        txt(p.label),
        p.tag,
        p.shiftId == null ? null : code[p.shiftId],
        has ? 'Có' : 'Ảnh chưa tải về máy',
      ]);
    }
    if (images) {
      sheets.add(ExportSheet(
        name: 'Ảnh',
        note: 'Ảnh của các ca trong kỳ và của phân thuốc, vật tư có dùng hoặc '
            'nhập xuất trong kỳ.',
        columns: const [
          ExportColumn('Mã'),
          ExportColumn('Ngày', _d),
          ExportColumn('Thuộc'),
          ExportColumn('Tên ca / mặt hàng'),
          ExportColumn('Nhãn'),
          ExportColumn('Mã ca'),
          ExportColumn('Có trong file PDF'),
        ],
        rows: photoRows,
      ));
    }

    final custom = span.label.isEmpty;
    return ExportReport(
      periodLabel: custom
          ? '${_dmy(span.from)} – ${_dmy(span.to)}'
          : span.unbounded
              ? 'Tất cả'
              : span.label,
      from: span.unbounded ? null : span.from,
      to: span.unbounded || openEnd ? null : span.to,
      createdAt: now,
      fileStem: span.unbounded
          ? 'farm-diary_tat-ca_${_ymd(now)}'
          : 'farm-diary_${season == null ? '' : '${ItemImage.slug(season.name)}_'}'
              '${_ymd(span.from)}-${_ymd(openEnd ? now : span.to)}',
      sheets: sheets,
      photos: out,
      anonymous: anonymous,
    );
  }

  Future<bool> _hasBlob(String id) async =>
      (await db.customSelect('SELECT 1 AS x FROM image_blobs WHERE id = ?',
              variables: [Variable.withString(id)]).getSingleOrNull()) !=
      null;

  /// Ảnh của kỳ còn thiếu ảnh gốc trên máy (chưa tải về, hoặc đã xóa ảnh gốc
  /// để giải phóng bộ nhớ): khoảng ngày cần tải từ Drive, null nếu đủ.
  Future<(DateTime, DateTime)?> missingRange(ExportReport r) async {
    DateTime? a, b;
    for (final p in r.photos) {
      if (p.blobId != null) {
        final n = await db.customSelect(
            'SELECT length("full") AS n FROM image_blobs WHERE id = ?',
            variables: [Variable.withString(p.blobId!)]).getSingleOrNull();
        if ((n?.read<int?>('n') ?? 0) > 0) continue;
      }
      if (a == null || p.date.isBefore(a)) a = p.date;
      if (b == null || p.date.isAfter(b)) b = p.date;
    }
    return a == null || b == null ? null : (a, Day.add(b, 1));
  }

  /// Dựng các file đã chọn.
  Future<List<ExportFile>> files(
    ExportReport r, {
    required bool markdown,
    required bool excel,
  }) async =>
      [
        if (markdown)
          ExportFile('${r.fileStem}.md', 'text/markdown',
              utf8.encode(ReportMarkdown.build(r))),
        if (excel)
          ExportFile(
              '${r.fileStem}.xlsx',
              'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
              ReportXlsx.build(r)),
        ...await _pdfs(r),
      ];

  Future<List<ExportFile>> _pdfs(ExportReport r) async {
    final repo = ImageRepository(db);
    // Ảnh mới được ưu tiên dùng ảnh gốc.
    var budget = maxPhotoBytes;
    final small = <String>{};
    for (final p in r.photos.reversed) {
      if (p.blobId == null) continue;
      final n = await db.customSelect(
          'SELECT length("full") AS n FROM image_blobs WHERE id = ?',
          variables: [Variable.withString(p.blobId!)]).getSingleOrNull();
      budget -= n?.read<int?>('n') ?? 0;
      if (budget < 0) small.add(p.code);
    }
    final done = <Uint8List>[];
    var pdf = PhotoPdf();
    var size = 0;
    for (final p in r.photos) {
      final id = p.blobId;
      if (id == null) continue;
      var b = small.contains(p.code) ? null : await repo.full(id);
      if (b == null || b.isEmpty) b = await repo.thumb(id);
      if (b == null || b.isEmpty) continue;
      if (PhotoPdf.jpegSize(b) == null) {
        // Ảnh PNG / WebP từ Drive.
        final x = img.decodeImage(b);
        if (x == null) continue;
        b = img.encodeJpg(x, quality: 78);
      }
      if (!pdf.isEmpty && size + b.length > maxPdfBytes) {
        done.add(pdf.finish());
        pdf = PhotoPdf();
        size = 0;
      }
      pdf.add(b, '${p.code}  ${_dmy(p.date)}  ${p.caption}');
      size += b.length;
    }
    if (!pdf.isEmpty) done.add(pdf.finish());
    return [
      for (final (i, b) in done.indexed)
        ExportFile(
            '${r.fileStem}_anh${done.length > 1 ? '-${i + 1}' : ''}.pdf',
            'application/pdf',
            b),
    ];
  }

  // =============================================================== các bảng

  static ExportSheet _overview({
    required DateSpan span,
    required DateSpan? prev,
    required List<CostFact> used,
    required List<CostFact> bought,
    required List<ExpenseEntry> expenses,
    required List<Shift> shifts,
    required List<LaborEntry> labor,
    required List<PaymentEntry> payments,
    required List<WeatherDailyRow> weather,
    required List<HarvestBatchView> batches,
    required List<HarvestBatchView> prevBatches,
    required int trees,
  }) {
    Map<String, num> of(DateSpan s, List<HarvestBatchView> hs) {
      final b = CostStats.of(facts: bought, expenses: expenses, span: s);
      final u = CostStats.of(facts: used, expenses: expenses, span: s);
      final revenue = hs.fold(0, (a, h) => a + h.revenue);
      final mine = [for (final x in shifts) if (s.contains(x.date)) x];
      return {
        'Thu hoạch (kg)': hs.fold(0.0, (a, h) => a + h.kg),
        'Tiền thu hoạch (đ)': revenue,
        'Chi phân thuốc, đã mua (đ)': b.drug,
        'Chi vật tư, đã mua (đ)': b.supply,
        'Chi công (đ)': b.labor,
        'Chi phí khác (đ)': b.other,
        'Tổng chi, tính theo đã mua (đ)': b.total,
        'Lãi hoặc lỗ, tính theo đã mua (đ)': revenue - b.total,
        'Phân thuốc đã dùng (đ)': u.drug,
        'Vật tư đã dùng (đ)': u.supply,
        'Tổng chi, tính theo đã dùng (đ)': u.total,
        'Lãi hoặc lỗ, tính theo đã dùng (đ)': revenue - u.total,
        if (trees > 0) 'Chi bình quân mỗi cây, theo đã mua (đ)': b.perTree(trees),
        'Số ca làm': mine.length,
        for (final st in ShiftStatus.values)
          'Số ca ${st.label.toLowerCase()}':
              mine.where((x) => x.status == st).length,
        'Số công': b.laborUnits,
        'Đã trả công (đ)': payments
            .where((p) => s.contains(p.date))
            .fold(0, (a, p) => a + p.amount),
        'Mưa đã ghi nhận (mm)': weather
            .where((w) => !w.isForecast && s.contains(w.date))
            .fold(0.0, (a, w) => a + (w.rain ?? 0)),
      };
    }

    final a = of(span, batches);
    final b = prev == null ? null : of(prev, prevBatches);
    final owed = labor.fold(0, (s, l) => s + l.amount) -
        payments.fold(0, (s, p) => s + p.amount);
    return ExportSheet(
      name: 'Tổng quan',
      note: prev == null
          ? ''
          : 'Kỳ trước: ${_dmy(prev.from)} đến ${_dmy(prev.to)}.',
      columns: [
        const ExportColumn('Chỉ tiêu'),
        const ExportColumn('Kỳ này', _m),
        if (b != null) const ExportColumn('Kỳ trước', _m),
        if (b != null) const ExportColumn('Thay đổi (%)', _n),
      ],
      rows: [
        for (final e in a.entries)
          [
            e.key,
            _round(e.value),
            if (b != null) _round(b[e.key] ?? 0),
            if (b != null)
              (b[e.key] ?? 0) == 0
                  ? null
                  : ((e.value - b[e.key]!) * 100 / b[e.key]!.abs()).round(),
          ],
        [
          'Còn nợ công tại ngày xuất (đ)',
          owed,
          if (b != null) null,
          if (b != null) null,
        ],
        if (trees > 0)
          [
            'Số cây kinh doanh hiện tại',
            trees,
            if (b != null) null,
            if (b != null) null,
          ],
      ],
    );
  }

  /// Thu, chi từng tháng trong kỳ (chỉ các tháng có số liệu).
  static ExportSheet _months(DateSpan span, List<CostFact> used,
      List<CostFact> bought, List<ExpenseEntry> expenses,
      List<HarvestBatchView> harvest) {
    // [mua thuốc, mua vật tư, công, khác, dùng thuốc, dùng vật tư, thu]
    final map = <int, List<int>>{};
    void add(DateTime d, int i, int v) {
      if (!span.contains(d)) return;
      (map[d.year * 12 + d.month - 1] ??= List.filled(7, 0))[i] += v;
    }

    for (final f in bought) {
      add(f.date, f.bucket.index, f.amount);
    }
    for (final e in expenses) {
      add(e.date, 3, e.amount);
    }
    for (final f in used) {
      if (f.bucket != CostBucket.labor) add(f.date, 4 + f.bucket.index, f.amount);
    }
    for (final h in harvest) {
      add(h.date, 6, h.revenue);
    }
    return ExportSheet(
      name: 'Thu chi theo tháng',
      columns: const [
        ExportColumn('Tháng'),
        ExportColumn('Mua phân thuốc (đ)', _m),
        ExportColumn('Mua vật tư (đ)', _m),
        ExportColumn('Công (đ)', _m),
        ExportColumn('Chi phí khác (đ)', _m),
        ExportColumn('Tổng chi theo đã mua (đ)', _m),
        ExportColumn('Phân thuốc đã dùng (đ)', _m),
        ExportColumn('Vật tư đã dùng (đ)', _m),
        ExportColumn('Tiền thu hoạch (đ)', _m),
      ],
      rows: [
        for (final k in map.keys.toList()..sort())
          [
            '${(k % 12 + 1).toString().padLeft(2, '0')}/${k ~/ 12}',
            ...map[k]!.take(4),
            map[k]!.take(4).fold<int>(0, (a, v) => a + v),
            ...map[k]!.skip(4),
          ],
      ],
    );
  }

  static List<Object?> _shiftRow(int i, Shift s, ShiftRow? r,
          Map<String, String> plots, String Function(String?) txt) =>
      [
        _shiftCode(i),
        s.date,
        txt(s.displayName),
        s.status.label,
        s.workType,
        [
          for (final id in r?.plotIds ?? const <String>[])
            if (plots[id] != null) plots[id]!,
        ].join(', '),
        r?.stage?.label,
        [r?.startTime, r?.endTime]
            .whereType<String>()
            .where((t) => t.isNotEmpty)
            .join(' – '),
        s.waterMin,
        s.weather,
        s.rainMm,
        s.materialCost,
        s.laborCost,
        s.totalCost,
        txt(r?.note),
      ];

  static String _shiftCode(int i) => 'C${(i + 1).toString().padLeft(3, '0')}';

  static String _source(
      String? src, Map<String, String> code, Map<String, Shift> shifts) {
    if (!StockSource.isShift(src)) {
      return switch (src) {
        StockSource.nhapMoi => 'Nhập khi tạo mặt hàng',
        StockSource.tonDau => 'Tồn đầu kỳ',
        _ => 'Ghi tay',
      };
    }
    final c = code[src];
    return c != null
        ? 'Ca $c'
        : shifts[src] == null
            ? 'Theo ca'
            : 'Ca ngày ${_dmy(shifts[src]!.date)}';
  }

  static String _planted(PlotRow p, List<PlotTreeGroupRow> groups) {
    final n = <int, int>{};
    final rows = PlotRows.decode(p.treeRows);
    if (rows.isNotEmpty) {
      for (final r in rows) {
        if (r.year != null) n[r.year!] = (n[r.year!] ?? 0) + r.count;
      }
    } else {
      for (final g in groups) {
        if (g.plotId == p.id) {
          n[g.plantedYear] = (n[g.plantedYear] ?? 0) + g.treeCount;
        }
      }
    }
    return [
      for (final y in n.keys.toList()..sort()) '$y: ${n[y]} cây',
    ].join('; ');
  }

  static String _dose(ItemRow? i) {
    if (i?.doseQty == null) return '';
    final w = i!.waterL;
    return '${_qty(i.doseQty!)} ${i.doseUnit ?? i.unit}'
        '${w == null ? '' : ' / ${_qty(w)} lít nước'}';
  }

  static num _round(num v) => v is int ? v : (v * 100).round() / 100;

  static String _qty(num v) =>
      v == v.roundToDouble() ? '${v.round()}' : '${_round(v)}';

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
