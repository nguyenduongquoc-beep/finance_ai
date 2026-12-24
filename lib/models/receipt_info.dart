import '../services/language_controller.dart';
import '../utils/formatters.dart';

const String kReceiptDocTypeRetailPos = 'retail_pos';
const String kReceiptDocTypeBankTransfer = 'bank_transfer';
const String kReceiptDocTypeEcommerce = 'ecommerce';
const String kReceiptDocTypeUtilityBill = 'utility_bill';
const String kReceiptDocTypeOther = 'other';

class ReceiptInfo {
  final String? address;
  final String merchant;
  final double total;
  final DateTime? date;
  final bool hasExplicitTime;
  final String? taxId;
  final List<ReceiptItem>? items;
  final String? paymentMethod;
  final String? rawText;

  /// Phân loại chứng từ: retail_pos | bank_transfer | ecommerce | utility_bill | other
  final String documentType;

  /// Gợi ý chiều giao dịch nếu ảnh thể hiện rõ: expense | income | null
  final String? transactionType;

  /// Mã tiền tệ (mặc định VND)
  final String currency;

  /// Số hóa đơn / Mã hóa đơn / Số tham chiếu giao dịch
  final String? receiptNumber;

  /// Các thành phần tổng hợp tài chính của hóa đơn
  final double? subtotal;
  final double? discount;
  final double? tax;
  final double? serviceFee;

  /// Chi tiết dành cho biên lai chuyển khoản / ví điện tử / hóa đơn dịch vụ
  final String? transferContent;
  final String? transferSummary;
  final String? counterpartyName;
  final String? counterpartyAccount;
  final String? counterpartyBank;

  /// Gợi ý danh mục theo ngữ nghĩa từ Gemini
  final String? suggestedCategory;

  /// Đánh dấu nếu tên cửa hàng hoặc địa chỉ có phần được AI suy luận từ chữ mờ
  final bool isLocationInferred;

  /// Danh sách ghi chú ngắn mô tả các trường được AI suy luận hoặc chữ mờ chưa chắc chắn
  final List<String> inferredFields;

  ReceiptInfo({
    required this.merchant,
    required this.total,
    this.date,
    this.hasExplicitTime = false,
    this.taxId,
    this.address,
    this.items,
    this.paymentMethod,
    this.rawText,
    this.documentType = kReceiptDocTypeRetailPos,
    this.transactionType,
    this.currency = 'VND',
    this.receiptNumber,
    this.subtotal,
    this.discount,
    this.tax,
    this.serviceFee,
    this.transferContent,
    this.transferSummary,
    this.counterpartyName,
    this.counterpartyAccount,
    this.counterpartyBank,
    this.suggestedCategory,
    this.isLocationInferred = false,
    this.inferredFields = const [],
  });

  bool get isBankTransfer => documentType == kReceiptDocTypeBankTransfer;
  bool get isUtilityBill => documentType == kReceiptDocTypeUtilityBill;
  bool get isEcommerce => documentType == kReceiptDocTypeEcommerce;

  bool get hasForeignCurrency {
    final norm = currency.trim().toUpperCase();
    return norm.isNotEmpty && norm != 'VND' && norm != 'VNĐ';
  }

  /// Kiểm tra hóa đơn có thông tin nào do AI suy luận từ chữ mờ cần người dùng lưu ý kiểm tra hay không
  bool get hasInferredData =>
      isLocationInferred ||
      inferredFields.isNotEmpty ||
      (items != null && items!.any((it) => it.isInferred));

  /// Tổng cộng các mặt hàng trích xuất được
  double get itemsSubtotal =>
      items?.fold<double>(0.0, (sum, it) => sum + it.amount) ?? 0.0;

  /// Tổng hóa đơn kỳ vọng theo công thức: Tạm tính (hoặc tổng món) - Giảm giá + Thuế + Phí
  double? get expectedCalculatedTotal {
    final hasItems = items != null && items!.isNotEmpty && itemsSubtotal > 0;
    final base = (subtotal != null && subtotal! > 0)
        ? subtotal!
        : (hasItems ? itemsSubtotal : null);
    if (base == null) return null;
    return base - (discount ?? 0.0) + (tax ?? 0.0) + (serviceFee ?? 0.0);
  }

  /// Kiểm tra sự chênh lệch đáng kể giữa (món - giảm giá + thuế + phí) và tổng thanh toán
  bool get hasTotalMismatch {
    if (total <= 0) return false;
    final expected = expectedCalculatedTotal;
    if (expected == null || expected <= 0) return false;
    final tolerance = hasForeignCurrency ? 0.05 : 100.0;
    return (expected - total).abs() > tolerance;
  }

  /// Kiểm tra xem có ít nhất 1 dòng mặt hàng bị lệch (SL * Đơn giá != Thành tiền)
  bool get hasItemPriceMismatch =>
      items != null && items!.any((it) => !it.isPriceConsistent);

  /// Định dạng tiền tệ linh hoạt theo đơn vị của hóa đơn
  String formatReceiptAmount(double value) =>
      formatAmountWithCurrency(value, currency);

  static String formatAmountWithCurrency(double value, String currency) {
    final norm = currency.trim().toUpperCase();
    if (norm.isEmpty || norm == 'VND' || norm == 'VNĐ') {
      return '${AppFormatters.number(value)}₫';
    }
    final isWhole = (value - value.roundToDouble()).abs() < 0.005;
    final formatted = isWhole
        ? value.round().toString()
        : value.toStringAsFixed(2);
    return '$formatted $norm';
  }

  /// Chuẩn hóa tên mặt hàng: ghép dòng ngắt bảng và làm sạch khoảng trắng thừa.
  static ({String text, bool wasRestored}) restoreItemDescription(
      String input) {
    final cleaned = input
        .replaceAll(RegExp(r'\s*\n+\s*'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return (text: cleaned, wasRestored: false);
  }

  /// Làm sạch thông tin địa chỉ / cửa hàng, loại bỏ tiền tố "Địa chỉ:" và mảnh ký tự rác.
  static ({String text, bool wasRestored}) cleanAndRestoreLocationPart(
      String? input) {
    if (input == null) return (text: '', wasRestored: false);
    var cleaned = input
        .replaceAll(RegExp(r'\s*\n+\s*'), ', ')
        .replaceAll(RegExp(r',\s*,+'), ', ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    if (cleaned.isEmpty) return (text: '', wasRestored: false);

    cleaned = cleaned
        .replaceFirst(
            RegExp(r'^(địa\s*chỉ|dia\s*chi|đ/c|đc|address)\s*[:\-]?\s*',
                caseSensitive: false),
            '')
        .trim();

    final segments = cleaned
        .split(',')
        .map((s) => s.trim())
        .where((s) =>
            s.isNotEmpty &&
            RegExp(r'[a-zA-ZÀ-ỹ0-9]').hasMatch(s) &&
            !RegExp(r'^[^a-zA-ZÀ-ỹ0-9]+$').hasMatch(s))
        .toList();

    return (text: segments.join(', '), wasRestored: false);
  }

  static String _stripDiacriticsForCompare(String input) {
    var s = input.toLowerCase().trim();
    const signs = [
      'aàáạảãâầấậẩẫăằắặẳẵ',
      'eèéẹẻẽêềếệểễ',
      'iìíịỉĩ',
      'oòóọỏõôồốộổỗơờớợởỡ',
      'uùúụủũưừứựửữ',
      'yỳýỵỷỹ',
      'dđ',
    ];
    for (final group in signs) {
      for (var i = 1; i < group.length; i++) {
        s = s.replaceAll(group[i], group[0]);
      }
    }
    return s.replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Loại bỏ phần tên chi nhánh ở cuối `merchant` nếu phần đó đã xuất hiện trong `address`
  /// (VD: "Kang Tea & Coffee - Bạch Đằng" + "20 Bạch Đằng..." -> "Kang Tea & Coffee").
  static String _deduplicateMerchantBranch(
      String merchant, String address) {
    final parts = merchant.split(RegExp(r'\s+[-–—]\s+'));
    if (parts.length < 2) return merchant;
    final tail = parts.last.trim();
    if (tail.isEmpty) return merchant;
    final normTail = _stripDiacriticsForCompare(tail)
        .replaceFirst(RegExp(r'^(chi nhanh|cn)\s+'), '');
    final normAddr = _stripDiacriticsForCompare(address);
    if (normTail.length >= 3 && normAddr.contains(normTail)) {
      return parts.sublist(0, parts.length - 1).join(' - ').trim();
    }
    return merchant;
  }

  /// Tạo chuỗi Địa điểm kết hợp hợp lý giữa tên cửa hàng (merchant) và địa chỉ (address).
  /// Với biên lai chuyển khoản không có địa chỉ thực tế, trả về chuỗi rỗng để tránh nhét tên người nhận vào Địa điểm.
  String get resolvedLocation {
    final cleanMerchant = merchant.trim();
    final cleanAddr = (address ?? '').trim();

    if (isBankTransfer && cleanAddr.isEmpty) {
      return '';
    }

    if (cleanMerchant.isNotEmpty && cleanAddr.isNotEmpty) {
      final normM = _stripDiacriticsForCompare(cleanMerchant);
      final normA = _stripDiacriticsForCompare(cleanAddr);
      if (normA.startsWith(normM) || normA.contains(normM)) {
        return cleanAddr;
      }
      if (normM.contains(normA)) {
        return cleanMerchant;
      }
      final dedupMerchant = _deduplicateMerchantBranch(cleanMerchant, cleanAddr);
      return '$dedupMerchant - $cleanAddr';
    }
    if (cleanMerchant.isNotEmpty) return cleanMerchant;
    if (cleanAddr.isNotEmpty) return cleanAddr;
    return '';
  }

  /// Tiêu đề tóm tắt 1 dòng sạch sẽ cho TransactionCard & dòng đầu Ghi chú
  String buildSummaryTitle() {
    final isEn = LanguageController.isEnglish;
    final cleanMerchant = merchant.trim();
    final party = (counterpartyName ?? '').trim().isNotEmpty
        ? counterpartyName!.trim()
        : cleanMerchant;

    if (isBankTransfer) {
      final summary = (transferSummary ?? '').trim();
      final rawContent = (transferContent ?? '')
          .replaceAll(RegExp(r'\s*\n+\s*'), ' ')
          .trim();

      if (summary.isNotEmpty && party.isNotEmpty) {
        final normSummary = _stripDiacriticsForCompare(summary);
        final normParty = _stripDiacriticsForCompare(party);
        if (normSummary.contains(normParty)) {
          return summary;
        }
        return '$summary — $party';
      }
      if (summary.isNotEmpty) return summary;

      final actionPrefix = transactionType == 'income'
          ? (isEn ? 'Received from' : 'Nhận từ')
          : (isEn ? 'Transfer to' : 'CK tới');
      if (party.isNotEmpty && rawContent.isNotEmpty) {
        return '$actionPrefix $party: $rawContent';
      }
      if (rawContent.isNotEmpty) return rawContent;
      if (party.isNotEmpty) return '$actionPrefix $party';
      return isEn ? 'Bank transfer' : 'Chuyển khoản';
    }

    if (isUtilityBill) {
      final summary = (transferSummary ?? '').trim();
      final itemDesc = (items != null && items!.isNotEmpty)
          ? items!.first.description.trim()
          : '';
      final descPart = summary.isNotEmpty ? summary : itemDesc;
      if (cleanMerchant.isNotEmpty && descPart.isNotEmpty) {
        return '$cleanMerchant — $descPart';
      }
      if (descPart.isNotEmpty) return descPart;
      if (cleanMerchant.isNotEmpty) return cleanMerchant;
    }

    if (items != null && items!.isNotEmpty) {
      final validItems = items!
          .where((it) => it.description.trim().isNotEmpty)
          .toList();
      if (validItems.length == 1) {
        final line = validItems.first.formatNoteLine(currency: currency);
        if (cleanMerchant.isNotEmpty) {
          return '$cleanMerchant — $line';
        }
        return line;
      }
      if (validItems.length > 1) {
        final countLabel = isEn
            ? '${validItems.length} items'
            : '${validItems.length} món';
        final totalLabel = total > 0 ? ' · ${formatReceiptAmount(total)}' : '';
        if (cleanMerchant.isNotEmpty) {
          return '$cleanMerchant ($countLabel$totalLabel)';
        }
        return '$countLabel${total > 0 ? ' (${formatReceiptAmount(total)})' : ''}';
      }
    }

    if (cleanMerchant.isNotEmpty) return cleanMerchant;
    if ((transferSummary ?? '').trim().isNotEmpty) {
      return transferSummary!.trim();
    }
    return '';
  }

  /// Tạo nội dung Ghi chú đầy đủ, rõ ràng (tên cửa hàng/mục đích + chi tiết món/SL/giá hoặc nội dung CK)
  String buildFormattedNote() {
    final isEn = LanguageController.isEnglish;
    final cleanMerchant = merchant.trim();

    if (isBankTransfer) {
      final lines = <String>[];
      final title = buildSummaryTitle();
      if (title.isNotEmpty) lines.add(title);

      final rawContent = (transferContent ?? '')
          .replaceAll(RegExp(r'\s*\n+\s*'), ' ')
          .trim();
      if (rawContent.isNotEmpty &&
          _stripDiacriticsForCompare(rawContent) !=
              _stripDiacriticsForCompare(title) &&
          !title.contains(rawContent)) {
        lines.add(isEn ? 'Transfer note: $rawContent' : 'Nội dung CK: $rawContent');
      }

      final acctParts = <String>[
        if ((counterpartyAccount ?? '').trim().isNotEmpty)
          counterpartyAccount!.trim(),
        if ((counterpartyBank ?? '').trim().isNotEmpty)
          counterpartyBank!.trim(),
      ];
      if (acctParts.isNotEmpty) {
        final partyLabel = transactionType == 'income'
            ? (isEn ? 'Sender account' : 'TK đối tác')
            : (isEn ? 'Beneficiary' : 'Thụ hưởng');
        lines.add('$partyLabel: ${acctParts.join(' - ')}');
      }

      if ((receiptNumber ?? '').trim().isNotEmpty) {
        lines.add(isEn
            ? 'Reference: ${receiptNumber!.trim()}'
            : 'Mã tham chiếu: ${receiptNumber!.trim()}');
      }
      return lines.join('\n');
    }

    if (items != null && items!.isNotEmpty) {
      final validLines = items!
          .map((it) => it.formatNoteLine(currency: currency))
          .where((line) => line.trim().isNotEmpty)
          .toList();

      if (validLines.isNotEmpty) {
        final hasAdjustments = (discount != null && discount! > 0) ||
            (tax != null && tax! > 0) ||
            (serviceFee != null && serviceFee! > 0);
        final hasRef = (receiptNumber ?? '').trim().isNotEmpty;

        if (validLines.length == 1 && !hasAdjustments && !hasRef) {
          return cleanMerchant.isNotEmpty
              ? '$cleanMerchant — ${validLines.first}'
              : validLines.first;
        }

        final buffer = <String>[];
        final refPart = hasRef ? ' (#${receiptNumber!.trim()})' : '';
        if (cleanMerchant.isNotEmpty) {
          final countStr = validLines.length > 1
              ? (isEn
                  ? ' · ${validLines.length} items'
                  : ' · ${validLines.length} món')
              : '';
          final totalStr = total > 0 ? ' · ${formatReceiptAmount(total)}' : '';
          buffer.add('$cleanMerchant$refPart ($countStr$totalStr)'
              .replaceFirst('( · ', '(')
              .replaceAll(' ()', ''));
        } else if (hasRef) {
          buffer.add('#${receiptNumber!.trim()}');
        }

        for (final line in validLines) {
          buffer.add('• $line');
        }
        if (discount != null && discount! > 0) {
          buffer.add(isEn
              ? 'Discount: -${formatReceiptAmount(discount!)}'
              : 'Giảm giá: -${formatReceiptAmount(discount!)}');
        }
        if (tax != null && tax! > 0) {
          buffer.add('VAT: ${formatReceiptAmount(tax!)}');
        }
        if (serviceFee != null && serviceFee! > 0) {
          buffer.add(isEn
              ? 'Fee: ${formatReceiptAmount(serviceFee!)}'
              : 'Phí dịch vụ/giao hàng: ${formatReceiptAmount(serviceFee!)}');
        }
        return buffer.join('\n');
      }
    }

    final fallbackLines = <String>[];
    final title = buildSummaryTitle();
    if (title.isNotEmpty) fallbackLines.add(title);
    if ((transferContent ?? '').trim().isNotEmpty &&
        !title.contains(transferContent!.trim())) {
      fallbackLines.add(transferContent!.trim());
    }
    if ((receiptNumber ?? '').trim().isNotEmpty) {
      fallbackLines.add(isEn
          ? 'Receipt No: ${receiptNumber!.trim()}'
          : 'Mã HĐ: ${receiptNumber!.trim()}');
    }
    return fallbackLines.join('\n');
  }

  /// Parse ngày & giờ linh hoạt (hỗ trợ ISO `yyyy-MM-ddTHH:mm`, `dd/MM/yyyy HH:mm`, `HH:mm dd/MM/yyyy`, `dd/MM/yyyy`).
  /// Không tự tràn ngày (VD 31/02 không tự nhảy sang 03/03).
  static ({DateTime? date, bool hasExplicitTime}) _parseFlexibleDateTime(
      dynamic raw) {
    if (raw == null) return (date: null, hasExplicitTime: false);
    final str = raw.toString().trim();
    if (str.isEmpty || str.toLowerCase() == 'null') {
      return (date: null, hasExplicitTime: false);
    }

    bool isValidYmd(int y, int m, int d) {
      if (y < 1990 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) {
        return false;
      }
      final dt = DateTime(y, m, d);
      return dt.year == y && dt.month == m && dt.day == d;
    }

    // 1. ISO date/datetime: yyyy-MM-dd[T ]HH:mm(:ss)
    final isoMatch = RegExp(
            r'^(\d{4})-(\d{1,2})-(\d{1,2})(?:[T\s](\d{1,2}):(\d{2})(?::(\d{2}))?)?')
        .firstMatch(str);
    if (isoMatch != null) {
      final y = int.parse(isoMatch.group(1)!);
      final m = int.parse(isoMatch.group(2)!);
      final d = int.parse(isoMatch.group(3)!);
      if (isValidYmd(y, m, d)) {
        final hh = int.tryParse(isoMatch.group(4) ?? '');
        final mm = int.tryParse(isoMatch.group(5) ?? '');
        if (hh != null && mm != null && hh >= 0 && hh <= 23 && mm >= 0 && mm <= 59) {
          return (date: DateTime(y, m, d, hh, mm), hasExplicitTime: true);
        }
        return (date: DateTime(y, m, d), hasExplicitTime: false);
      }
      return (date: null, hasExplicitTime: false);
    }

    // 2. HH:mm[:ss] dd/MM/yyyy (thông báo ngân hàng)
    final timeFirstMatch = RegExp(
            r'^(\d{1,2}):(\d{2})(?::\d{2})?\s+(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{2,4})')
        .firstMatch(str);
    if (timeFirstMatch != null) {
      final hh = int.parse(timeFirstMatch.group(1)!);
      final mm = int.parse(timeFirstMatch.group(2)!);
      final d = int.parse(timeFirstMatch.group(3)!);
      final m = int.parse(timeFirstMatch.group(4)!);
      var y = int.parse(timeFirstMatch.group(5)!);
      if (y < 100) y += 2000;
      if (isValidYmd(y, m, d) && hh >= 0 && hh <= 23 && mm >= 0 && mm <= 59) {
        return (date: DateTime(y, m, d, hh, mm), hasExplicitTime: true);
      }
      return (date: null, hasExplicitTime: false);
    }

    // 3. dd/MM/yyyy [HH:mm[:ss]] hoặc dd-MM-yyyy [HH:mm]
    final dmyMatch = RegExp(
            r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{2,4})(?:\s+(\d{1,2}):(\d{2})(?::\d{2})?)?')
        .firstMatch(str);
    if (dmyMatch != null) {
      final d = int.parse(dmyMatch.group(1)!);
      final m = int.parse(dmyMatch.group(2)!);
      var y = int.parse(dmyMatch.group(3)!);
      if (y < 100) y += 2000;
      if (isValidYmd(y, m, d)) {
        final hh = int.tryParse(dmyMatch.group(4) ?? '');
        final mm = int.tryParse(dmyMatch.group(5) ?? '');
        if (hh != null && mm != null && hh >= 0 && hh <= 23 && mm >= 0 && mm <= 59) {
          return (date: DateTime(y, m, d, hh, mm), hasExplicitTime: true);
        }
        return (date: DateTime(y, m, d), hasExplicitTime: false);
      }
      return (date: null, hasExplicitTime: false);
    }

    final fallback = DateTime.tryParse(str);
    if (fallback != null) {
      return (
        date: fallback,
        hasExplicitTime: fallback.hour != 0 || fallback.minute != 0,
      );
    }
    return (date: null, hasExplicitTime: false);
  }

  /// Parse số tiền an toàn, tránh lỗi nhân 100 khi gặp đuôi thập phân `.00`/`,00`
  /// (VD: `50,000.00` -> `50000`, `19.99 USD` -> `19.99`, `-15.000` -> `-15000` hoặc `15000`).
  static double parseAmountValue(
    dynamic raw, {
    bool allowNegative = false,
  }) {
    if (raw == null) return 0.0;
    if (raw is num) {
      final val = raw.toDouble();
      return allowNegative ? val : val.abs();
    }
    var str = raw.toString().trim();
    if (str.isEmpty ||
        str.toLowerCase() == 'null' ||
        str.toLowerCase() == 'none') {
      return 0.0;
    }

    final isParenNegative = str.startsWith('(') && str.endsWith(')');
    final hasMinus = str.contains('-') || isParenNegative;

    // Giữ lại chữ số, dấu '.' và ','
    var numeric = str.replaceAll(RegExp(r'[^\d.,]'), '');
    if (numeric.isEmpty) return 0.0;

    // Xóa dấu phân cách ở đầu/cuối nếu bị kẹt ký tự
    numeric = numeric.replaceAll(RegExp(r'^[.,]+|[.,]+$'), '');
    if (numeric.isEmpty) return 0.0;

    double parsed;
    // Kiểm tra phần thập phân ở cuối (1 hoặc 2 chữ số sau dấu phân cách cuối cùng, VD: 50,000.00 | 50.000,00 | 19.99)
    final decMatch = RegExp(r'^(.*?)([.,])(\d{1,2})$').firstMatch(numeric);
    if (decMatch != null) {
      final intPartRaw = decMatch.group(1)!;
      final decPart = decMatch.group(3)!;
      final intDigits = intPartRaw.replaceAll(RegExp(r'[^\d]'), '');
      parsed = double.tryParse('$intDigits.$decPart') ?? 0.0;
    } else {
      // Toàn bộ dấu '.' hoặc ',' đều là phân cách hàng nghìn (VD: 50.000 hoặc 14,107,500)
      final digits = numeric.replaceAll(RegExp(r'[^\d]'), '');
      parsed = double.tryParse(digits) ?? 0.0;
    }

    if (hasMinus && allowNegative) {
      return -parsed;
    }
    return parsed;
  }

  static double _parseFlexibleAmount(dynamic raw) =>
      parseAmountValue(raw, allowNegative: false);

  static double? _parseNullableAmount(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      final val = raw.toDouble().abs();
      return val > 0 ? val : null;
    }
    final str = raw.toString().trim();
    if (str.isEmpty ||
        str.toLowerCase() == 'null' ||
        str.toLowerCase() == 'none') {
      return null;
    }
    final parsed = parseAmountValue(str, allowNegative: false);
    return parsed > 0 ? parsed : null;
  }

  static double? _parseNullableQuantity(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) {
      final val = raw.toDouble();
      return val > 0 ? val : null;
    }
    final str = raw.toString().trim();
    if (str.isEmpty ||
        str.toLowerCase() == 'null' ||
        str.toLowerCase() == 'none') {
      return null;
    }
    final normalized =
        str.replaceAll(',', '.').replaceAll(RegExp(r'[^\d\.]'), '');
    if (normalized.isEmpty) return null;
    final parsed = double.tryParse(normalized);
    return (parsed != null && parsed > 0) ? parsed : null;
  }

  static String? _cleanNullableString(dynamic raw) {
    if (raw == null) return null;
    final str = raw.toString().trim();
    if (str.isEmpty ||
        str.toLowerCase() == 'null' ||
        str.toLowerCase() == 'none' ||
        str.toLowerCase() == 'n/a') {
      return null;
    }
    return str;
  }

  static String _normalizeDocumentType(
    dynamic rawType, {
    required List<ReceiptItem>? items,
    required String? transferContent,
    required String? counterpartyAccount,
    required String? counterpartyBank,
    required String? address,
  }) {
    final str = (rawType ?? '').toString().trim().toLowerCase();
    switch (str) {
      case kReceiptDocTypeRetailPos:
      case kReceiptDocTypeBankTransfer:
      case kReceiptDocTypeEcommerce:
      case kReceiptDocTypeUtilityBill:
      case kReceiptDocTypeOther:
        return str;
    }
    if ((transferContent != null && transferContent.isNotEmpty) ||
        (counterpartyAccount != null && counterpartyAccount.isNotEmpty) ||
        (counterpartyBank != null && counterpartyBank.isNotEmpty)) {
      return kReceiptDocTypeBankTransfer;
    }
    if (items != null && items.isNotEmpty) {
      return kReceiptDocTypeRetailPos;
    }
    if (address != null && address.isNotEmpty) {
      return kReceiptDocTypeRetailPos;
    }
    return kReceiptDocTypeOther;
  }

  factory ReceiptInfo.fromJson(
    Map<String, dynamic> json, {
    String? rawText,
  }) {
    final paymentRaw =
        json['paymentMethod'] ?? json['payment_method'] ?? json['wallet'];

    final rawMerchant = (json['merchant'] ?? '').toString().trim();
    final restoredMerchant = cleanAndRestoreLocationPart(rawMerchant);

    final rawAddress = _cleanNullableString(json['address']);
    final restoredAddress = cleanAndRestoreLocationPart(rawAddress);

    final parsedItems = json['items'] is List
        ? (json['items'] as List)
            .whereType<Map>()
            .map((e) => ReceiptItem.fromJson(Map<String, dynamic>.from(e)))
            .where((it) => it.description.isNotEmpty)
            .toList()
        : null;

    final List<String> inferredList = [];
    if (json['inferredFields'] is List) {
      for (final entry in (json['inferredFields'] as List)) {
        final s = entry.toString().trim();
        if (s.isNotEmpty && s.toLowerCase() != 'null') {
          inferredList.add(s);
        }
      }
    }

    final bool locInferred = (json['isLocationInferred'] == true) ||
        restoredMerchant.wasRestored ||
        restoredAddress.wasRestored;

    if (parsedItems != null) {
      for (final item in parsedItems) {
        if (item.isInferred) {
          final msg = LanguageController.isEnglish
              ? 'Item "${item.description}" was restored from blurry text'
              : 'Mặt hàng "${item.description}" được khôi phục từ chữ mờ';
          if (!inferredList.contains(msg)) {
            inferredList.add(msg);
          }
        }
      }
    }

    final transferContent = _cleanNullableString(
      json['transferContent'] ?? json['transfer_content'],
    );
    final transferSummary = _cleanNullableString(
      json['transferSummary'] ?? json['transfer_summary'],
    );
    final counterpartyName = _cleanNullableString(
      json['counterpartyName'] ?? json['counterparty_name'] ?? json['recipient'],
    );
    final counterpartyAccount = _cleanNullableString(
      json['counterpartyAccount'] ?? json['counterparty_account'],
    );
    final counterpartyBank = _cleanNullableString(
      json['counterpartyBank'] ?? json['counterparty_bank'],
    );
    final receiptNumber = _cleanNullableString(
      json['receiptNumber'] ?? json['receipt_number'] ?? json['referenceCode'],
    );
    final suggestedCategory = _cleanNullableString(
      json['suggestedCategory'] ?? json['suggested_category'],
    );

    final rawTxType = _cleanNullableString(
      json['transactionType'] ?? json['transaction_type'],
    )?.toLowerCase();
    final normalizedTxType =
        (rawTxType == 'expense' || rawTxType == 'income') ? rawTxType : null;

    final rawCurrency =
        _cleanNullableString(json['currency'])?.toUpperCase() ?? 'VND';
    final currency = rawCurrency == 'VNĐ' ? 'VND' : rawCurrency;

    final subtotal = _parseNullableAmount(json['subtotal']);
    final discount = _parseNullableAmount(json['discount']);
    final tax = _parseNullableAmount(json['tax'] ?? json['vat']);
    final serviceFee = _parseNullableAmount(
      json['serviceFee'] ?? json['service_fee'] ?? json['shippingFee'],
    );

    double parsedTotal = _parseFlexibleAmount(json['total']);
    if (parsedTotal <= 0 && parsedItems != null && parsedItems.isNotEmpty) {
      final sumItems =
          parsedItems.fold<double>(0.0, (sum, it) => sum + it.amount);
      parsedTotal =
          (sumItems - (discount ?? 0.0) + (tax ?? 0.0) + (serviceFee ?? 0.0))
              .clamp(0.0, double.infinity);
    }

    final parsedDateInfo = _parseFlexibleDateTime(json['date']);
    final docType = _normalizeDocumentType(
      json['documentType'] ?? json['document_type'],
      items: parsedItems,
      transferContent: transferContent,
      counterpartyAccount: counterpartyAccount,
      counterpartyBank: counterpartyBank,
      address: restoredAddress.text,
    );

    final effectiveMerchant = restoredMerchant.text.isNotEmpty
        ? restoredMerchant.text
        : (counterpartyName ?? '');

    return ReceiptInfo(
      merchant: effectiveMerchant,
      total: parsedTotal,
      date: parsedDateInfo.date,
      hasExplicitTime: parsedDateInfo.hasExplicitTime ||
          json['hasExplicitTime'] == true,
      taxId: _cleanNullableString(json['taxId']),
      address: restoredAddress.text.isNotEmpty ? restoredAddress.text : null,
      paymentMethod: _cleanNullableString(paymentRaw),
      rawText: _cleanNullableString(rawText ?? json['rawText']),
      items: parsedItems,
      documentType: docType,
      transactionType: normalizedTxType,
      currency: currency,
      receiptNumber: receiptNumber,
      subtotal: subtotal,
      discount: discount,
      tax: tax,
      serviceFee: serviceFee,
      transferContent: transferContent,
      transferSummary: transferSummary,
      counterpartyName: counterpartyName,
      counterpartyAccount: counterpartyAccount,
      counterpartyBank: counterpartyBank,
      suggestedCategory: suggestedCategory,
      isLocationInferred: locInferred,
      inferredFields: inferredList,
    );
  }

  /// Trích xuất thông tin hóa đơn cục bộ (Offline Layer 3) trực tiếp từ văn bản ML Kit
  /// khi toàn bộ các nhà cung cấp Cloud AI (Gemini / Groq / OpenRouter) đều quá tải hoặc không khả dụng.
  static ReceiptInfo? fromRawOcrTextFallback(String rawText) {
    final cleanedRaw = rawText.trim();
    if (cleanedRaw.isEmpty) return null;

    final rawLines = cleanedRaw
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (rawLines.isEmpty) return null;

    final normFull = _stripDiacriticsForCompare(cleanedRaw);
    final isBank = normFull.contains('giao dich thanh cong') ||
        normFull.contains('chuyen tien thanh cong') ||
        normFull.contains('chuyen khoan thanh cong') ||
        normFull.contains('don vi thu huong') ||
        normFull.contains('tai khoan thu huong') ||
        normFull.contains('tai khoan dinh danh') ||
        (normFull.contains('so tham chieu') &&
            (normFull.contains('noi dung') || normFull.contains('thu huong')));

    final dateResult = _extractDateTimeFromRawLines(rawLines);
    final inferredNote = LanguageController.isEnglish
        ? 'Extracted locally on device while cloud AI servers were busy — please double-check details'
        : 'Trích xuất cục bộ trên thiết bị do máy chủ AI đang quá tải — vui lòng kiểm tra lại chi tiết';

    if (isBank) {
      return _parseBankTransferFromRawLines(
        rawLines: rawLines,
        rawText: cleanedRaw,
        date: dateResult.date,
        hasExplicitTime: dateResult.hasExplicitTime,
        inferredNote: inferredNote,
      );
    }

    return _parseRetailPosFromRawLines(
      rawLines: rawLines,
      rawText: cleanedRaw,
      date: dateResult.date,
      hasExplicitTime: dateResult.hasExplicitTime,
      inferredNote: inferredNote,
    );
  }

  static ({DateTime? date, bool hasExplicitTime}) _extractDateTimeFromRawLines(
    List<String> lines,
  ) {
    // 1. Ưu tiên dòng có cả ngày lẫn giờ trên cùng dòng (dd/MM/yyyy HH:mm[:ss] hoặc HH:mm dd/MM/yyyy)
    final dmyHms = RegExp(
      r'\b(\d{1,2}[\/\-]\d{1,2}[\/\-]\d{2,4})\s+(\d{1,2})[:.](\d{2})(?:[:.]\d{2})?\b',
    );
    final hmDmy = RegExp(
      r'\b(\d{1,2})[:.](\d{2})(?:[:.]\d{2})?\s+(\d{1,2}[\/\-]\d{1,2}[\/\-]\d{2,4})\b',
    );
    for (final line in lines) {
      final m1 = dmyHms.firstMatch(line);
      if (m1 != null) {
        final parsed = _parseFlexibleDateTime(
          '${m1.group(1)} ${m1.group(2)}:${m1.group(3)}',
        );
        if (parsed.date != null) return parsed;
      }
      final m2 = hmDmy.firstMatch(line);
      if (m2 != null) {
        final parsed = _parseFlexibleDateTime(
          '${m2.group(3)} ${m2.group(1)}:${m2.group(2)}',
        );
        if (parsed.date != null) return parsed;
      }
    }

    // 2. Tìm ngày riêng và giờ riêng (VD: "Ngày: 05/11/2026" và "Giờ ra: 17:35" hoặc "Giờ ra: 17 35")
    DateTime? foundDate;
    final dateRegex = RegExp(r'\b(\d{1,2}[\/\-]\d{1,2}[\/\-]\d{2,4})\b');
    for (final pass in [0, 1]) {
      for (final line in lines) {
        final norm = _stripDiacriticsForCompare(line);
        if (pass == 0 && !norm.contains('ngay') && !norm.contains('date')) {
          continue;
        }
        final m = dateRegex.firstMatch(line);
        if (m != null) {
          final parsed = _parseFlexibleDateTime(m.group(1));
          if (parsed.date != null) {
            foundDate = parsed.date;
            break;
          }
        }
      }
      if (foundDate != null) break;
    }

    int? hour;
    int? minute;
    final labeledTimeRegex = RegExp(
      r'(?:gio\s*ra|gio\s*vao|thoi\s*gian|time|gio)\s*[:\-]?\s*(\d{1,2})\s*[:.\s]\s*(\d{2})\b',
    );
    for (final line in lines) {
      final norm = _stripDiacriticsForCompare(line);
      // Ưu tiên "giờ ra" hơn "giờ vào" nếu cùng dòng có cả hai
      final matches = labeledTimeRegex.allMatches(norm).toList();
      if (matches.isNotEmpty) {
        final chosen = matches.last;
        final hh = int.tryParse(chosen.group(1) ?? '');
        final mm = int.tryParse(chosen.group(2) ?? '');
        if (hh != null && mm != null && hh >= 0 && hh <= 23 && mm >= 0 && mm <= 59) {
          hour = hh;
          minute = mm;
          if (norm.contains('gio ra')) break;
        }
      }
    }

    if (foundDate != null) {
      if (hour != null && minute != null) {
        return (
          date: DateTime(
            foundDate.year,
            foundDate.month,
            foundDate.day,
            hour,
            minute,
          ),
          hasExplicitTime: true,
        );
      }
      return (date: foundDate, hasExplicitTime: false);
    }

    return (date: null, hasExplicitTime: false);
  }

  static ReceiptInfo? _parseBankTransferFromRawLines({
    required List<String> rawLines,
    required String rawText,
    required DateTime? date,
    required bool hasExplicitTime,
    required String inferredNote,
  }) {
    String? sourceBank;
    String? counterpartyName;
    String? counterpartyAccount;
    String? counterpartyBank;
    String? transferContent;
    String? receiptNumber;
    double total = 0.0;

    const knownBanks = <String, String>{
      'vietcombank': 'Vietcombank',
      'vcb': 'Vietcombank',
      'techcombank': 'Techcombank',
      'mbbank': 'MB Bank',
      'mb bank': 'MB Bank',
      'bidv': 'BIDV',
      'vietinbank': 'VietinBank',
      'acb': 'ACB',
      'vpbank': 'VPBank',
      'tpbank': 'TPBank',
      'sacombank': 'Sacombank',
      'agribank': 'Agribank',
      'cake': 'Cake',
      'timo': 'Timo',
      'momo': 'MoMo',
      'zalopay': 'ZaloPay',
      'vnpay': 'VNPay',
      'shopeepay': 'ShopeePay',
    };

    // Tìm ngân hàng nguồn ở tiêu đề / thông báo đầu biên lai (trước dòng "Đến" / "Đơn vị thụ hưởng")
    for (var i = 0; i < rawLines.length && i < 6; i++) {
      final norm = _stripDiacriticsForCompare(rawLines[i]);
      if (norm.startsWith('tai:') ||
          norm.startsWith('ngan hang nhan') ||
          norm.startsWith('ngan hang thu huong')) {
        continue;
      }
      for (final entry in knownBanks.entries) {
        if (RegExp('\\b${RegExp.escape(entry.key)}\\b').hasMatch(norm)) {
          sourceBank = entry.value;
          break;
        }
      }
      if (sourceBank != null) break;
    }

    String cleanCellLine(String s) =>
        s.replaceAll('|', ' ').replaceAll(RegExp(r'\s{2,}'), ' ').trim();

    bool isSectionStopLabel(String norm) {
      return norm.startsWith('so tham chieu') ||
          norm.startsWith('ma giao dich') ||
          norm.startsWith('chia se') ||
          norm.startsWith('luu anh') ||
          norm.startsWith('luu danh ba') ||
          norm.startsWith('ve trang chu') ||
          norm.startsWith('giao dich moi') ||
          norm.startsWith('thoi gian') ||
          norm.startsWith('tai:') ||
          norm.startsWith('tai ') ||
          norm.startsWith('den:') ||
          norm.startsWith('don vi thu huong') ||
          norm.startsWith('tai khoan');
    }

    for (var i = 0; i < rawLines.length; i++) {
      final line = cleanCellLine(rawLines[i]);
      final norm = _stripDiacriticsForCompare(line);

      // Bỏ qua dòng chứa số dư cuối để không nhầm với tổng tiền giao dịch
      if (!norm.contains('so du')) {
        // Dòng số tiền nổi bật kèm VND / đ (VD: "14,107,500 VND" hoặc "Số tiền: - 14,107,500 VND")
        final amtMatch = RegExp(
          r'(?:so\s*tien\s*[:\-]?\s*)?[-+]?\s*(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{1,2})?)\s*(?:vnd|vnđ|đ|d)\b',
          caseSensitive: false,
        ).firstMatch(line);
        if (amtMatch != null && total <= 0) {
          final candidate = parseAmountValue(amtMatch.group(1));
          if (candidate > 0) {
            total = candidate;
          }
        }
      } else if (total <= 0) {
        // Trường hợp dòng gộp thông báo: "Số tiền: - 14,107,500 VND Số dư cuối: 97,169 VND"
        final inlineAmt = RegExp(
          r'so\s*tien\s*[:\-]?\s*[-+]?\s*(\d{1,3}(?:[.,]\d{3})+)\s*(?:vnd|vnđ|đ|d)\b',
          caseSensitive: false,
        ).firstMatch(_stripDiacriticsForCompare(line));
        if (inlineAmt != null) {
          final candidate = parseAmountValue(inlineAmt.group(1));
          if (candidate > 0) total = candidate;
        }
      }

      // Đến / Người nhận / Đơn vị thụ hưởng
      final recipientMatch = RegExp(
        r'^(?:đến|den|người\s*nhận|nguoi\s*nhan|đơn\s*vị\s*thụ\s*hưởng|don\s*vi\s*thu\s*huong|tên\s*người\s*nhận)\s*[:\-]?\s*(.*)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (recipientMatch != null) {
        var val = recipientMatch.group(1)!.trim();
        if (val.isEmpty && i + 1 < rawLines.length) {
          val = cleanCellLine(rawLines[i + 1]);
        } else if (i + 1 < rawLines.length) {
          // Trường hợp tên đơn vị thụ hưởng bị ngắt xuống dòng kế tiếp kèm "/6500465078"
          final nextLine = cleanCellLine(rawLines[i + 1]);
          final nextNorm = _stripDiacriticsForCompare(nextLine);
          if (!isSectionStopLabel(nextNorm) &&
              !nextNorm.startsWith('noi dung') &&
              RegExp(r'^[A-ZÀ-Ỹ0-9\s\/]+$').hasMatch(nextLine) &&
              nextLine.contains('/')) {
            val = '$val $nextLine';
          }
        }
        if (val.contains('/')) {
          final parts = val.split('/');
          final namePart = parts.first.trim();
          final accPart = parts.sublist(1).join('/').trim();
          counterpartyName ??= namePart.isNotEmpty ? namePart : null;
          if (accPart.isNotEmpty) {
            counterpartyAccount ??= accPart;
          }
        } else if (val.isNotEmpty) {
          counterpartyName ??= val;
        }
      }

      // Tài khoản định danh / Số tài khoản nhận
      final accMatch = RegExp(
        r'^(?:tài\s*khoản\s*định\s*danh|tai\s*khoan\s*dinh\s*danh|số\s*tài\s*khoản|so\s*tai\s*khoan|tài\s*khoản\s*nhận|stk)\s*[:\-]?\s*([A-Za-z0-9\-]+)',
        caseSensitive: false,
      ).firstMatch(line);
      if (accMatch != null) {
        counterpartyAccount ??= accMatch.group(1)!.trim();
      }

      // Ngân hàng thụ hưởng ("Tại: BIDV" / "Ngân hàng nhận: ...")
      final bankMatch = RegExp(
        r'^(?:tại|tai|ngân\s*hàng\s*(?:nhận|thụ\s*hưởng)|ngan\s*hang\s*(?:nhan|thu\s*huong))\s*[:\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (bankMatch != null) {
        counterpartyBank ??= bankMatch.group(1)!.trim();
      }

      // Nội dung chuyển khoản (1-2 dòng)
      if (norm == 'noi dung' ||
          norm.startsWith('noi dung:') ||
          norm.startsWith('noi dung chuyen') ||
          norm.startsWith('loi nhan:')) {
        final afterColon = line.contains(':')
            ? line.substring(line.indexOf(':') + 1).trim()
            : '';
        final contentParts = <String>[
          if (afterColon.isNotEmpty) afterColon,
        ];
        for (var j = i + 1; j < rawLines.length && contentParts.length < 2; j++) {
          final nextClean = cleanCellLine(rawLines[j]);
          final nextNorm = _stripDiacriticsForCompare(nextClean);
          if (isSectionStopLabel(nextNorm)) break;
          contentParts.add(nextClean);
        }
        if (contentParts.isNotEmpty) {
          transferContent = contentParts.join(' ').trim();
        }
      }

      // Số tham chiếu / Mã giao dịch
      if (norm == 'so tham chieu' ||
          norm.startsWith('so tham chieu:') ||
          norm == 'ma giao dich' ||
          norm.startsWith('ma giao dich:')) {
        final afterColon = line.contains(':')
            ? line.substring(line.indexOf(':') + 1).trim()
            : '';
        if (afterColon.isNotEmpty) {
          receiptNumber ??= afterColon;
        } else if (i + 1 < rawLines.length) {
          final nextClean = cleanCellLine(rawLines[i + 1]);
          final nextNorm = _stripDiacriticsForCompare(nextClean);
          if (!isSectionStopLabel(nextNorm) &&
              RegExp(r'^[A-Za-z0-9\-_]{4,}$').hasMatch(nextClean)) {
            receiptNumber ??= nextClean;
          }
        }
      }
    }

    if (total <= 0 &&
        (counterpartyName == null || counterpartyName.isEmpty) &&
        (transferContent == null || transferContent.isEmpty)) {
      return null;
    }

    return ReceiptInfo(
      merchant: counterpartyName ?? sourceBank ?? '',
      total: total,
      date: date,
      hasExplicitTime: hasExplicitTime,
      paymentMethod: sourceBank,
      rawText: rawText,
      documentType: kReceiptDocTypeBankTransfer,
      transactionType: 'expense',
      currency: 'VND',
      receiptNumber: receiptNumber,
      transferContent: transferContent,
      counterpartyName: counterpartyName,
      counterpartyAccount: counterpartyAccount,
      counterpartyBank: counterpartyBank,
      inferredFields: [inferredNote],
    );
  }

  static ReceiptInfo? _parseRetailPosFromRawLines({
    required List<String> rawLines,
    required String rawText,
    required DateTime? date,
    required bool hasExplicitTime,
    required String inferredNote,
  }) {
    String merchant = '';
    String? address;
    String? receiptNumber;
    String? paymentMethod;
    double? subtotal;
    double? discount;
    double? tax;
    double primaryTotal = 0.0;
    double fallbackSubtotalTotal = 0.0;
    final items = <ReceiptItem>[];

    bool isIgnoredMoneyLine(String norm) {
      return norm.contains('tien nhan') ||
          norm.contains('khach dua') ||
          norm.contains('tien thua') ||
          norm.contains('tien thoi') ||
          norm.contains('thoi lai') ||
          norm.contains('so du') ||
          norm.contains('sdt') ||
          norm.contains('hotline') ||
          norm.contains('mst');
    }

    bool isNonItemKeywordLine(String norm) {
      return isIgnoredMoneyLine(norm) ||
          norm.contains('hoa don') ||
          norm.startsWith('so hd') ||
          norm.startsWith('ma hd') ||
          norm.startsWith('ban:') ||
          norm.startsWith('gio vao') ||
          norm.startsWith('gio ra') ||
          norm.startsWith('ngay:') ||
          norm.startsWith('dia chi') ||
          norm.contains('ten mon') ||
          norm.contains('don gia') ||
          norm.startsWith('thanh tien') ||
          norm.startsWith('tam tinh') ||
          norm.startsWith('tong tien') ||
          norm.startsWith('tong cong') ||
          norm.startsWith('tong thanh toan') ||
          norm.startsWith('giam gia') ||
          norm.startsWith('chiet khau') ||
          norm.startsWith('vat') ||
          norm.startsWith('thue') ||
          norm.contains('thanh toan') ||
          norm.contains('wifi') ||
          norm.contains('cam on') ||
          norm.contains('powered by');
    }

    bool inHeaderZone = true;
    bool lastLineWasAddress = false;
    bool inItemsZone = false;

    for (var i = 0; i < rawLines.length; i++) {
      final rawLine = rawLines[i];
      final cleanLine =
          rawLine.replaceAll('|', ' ').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
      final norm = _stripDiacriticsForCompare(cleanLine);

      if (norm.contains('hoa don') ||
          norm.startsWith('so hd') ||
          norm.startsWith('ma hd') ||
          norm.startsWith('ban:') ||
          norm.contains('ten mon')) {
        inHeaderZone = false;
        lastLineWasAddress = false;
      }

      // Mã HĐ / Số HĐ
      final receiptNoMatch = RegExp(
        r'(?:mã\s*hđ|ma\s*hd|số\s*hđ|so\s*hd|bill\s*no|số\s*phiếu)\s*[:.]?\s*(#[A-Za-z0-9\-_]+|[A-Za-z0-9\-_]{3,})',
        caseSensitive: false,
      ).firstMatch(cleanLine);
      if (receiptNoMatch != null) {
        final candidate = receiptNoMatch.group(1)!.trim();
        // Ưu tiên mã có ký tự '#' (như #C9GIS, #VRVFX) hoặc gán nếu chưa có
        if (receiptNumber == null || candidate.startsWith('#')) {
          receiptNumber = candidate;
        }
      }

      // Địa chỉ ở phần đầu hóa đơn
      if (norm.startsWith('dia chi') ||
          norm.startsWith('d/c:') ||
          norm.startsWith('dc:')) {
        address = cleanAndRestoreLocationPart(cleanLine).text;
        lastLineWasAddress = true;
        continue;
      }
      if (inHeaderZone && lastLineWasAddress && address != null) {
        address = cleanAndRestoreLocationPart('$address, $cleanLine').text;
        lastLineWasAddress = false;
        continue;
      }

      // Tên cửa hàng: dòng đầu tiên ở vùng header không phải địa chỉ / SĐT
      if (inHeaderZone &&
          merchant.isEmpty &&
          !norm.startsWith('dt:') &&
          !norm.startsWith('sdt') &&
          !norm.startsWith('tel')) {
        merchant = cleanAndRestoreLocationPart(cleanLine).text;
        continue;
      }

      // Phương thức thanh toán
      if (paymentMethod == null) {
        if (norm.contains('tien mat')) {
          paymentMethod = 'Tiền mặt';
        } else if (norm.contains('momo')) {
          paymentMethod = 'MoMo';
        } else if (norm.contains('zalopay')) {
          paymentMethod = 'ZaloPay';
        } else if (norm.contains('vnpay')) {
          paymentMethod = 'VNPay';
        } else if (norm.contains('chuyen khoan')) {
          paymentMethod = 'Chuyển khoản';
        }
      }

      // Nhận diện tiêu đề bảng món ăn
      if (norm.contains('ten mon') ||
          (norm.contains('don gia') && norm.contains('thanh tien'))) {
        inItemsZone = true;
        continue;
      }

      // Kết thúc vùng bảng món khi gặp các dòng tổng kết dưới chân bảng
      if (norm.startsWith('thanh tien') ||
          norm.startsWith('tam tinh') ||
          norm.startsWith('tong tien') ||
          norm.startsWith('tong cong') ||
          norm.startsWith('tong thanh toan')) {
        inItemsZone = false;
      }

      // Parse dòng mặt hàng dạng cột ngăn bởi '|' hoặc khoảng trắng
      final parsedItem = _tryParsePosItemRow(rawLine, norm);
      if (parsedItem != null && !isNonItemKeywordLine(norm)) {
        items.add(parsedItem);
        inItemsZone = true;
        continue;
      }

      // Dòng tên món bị ngắt xuống hàng kế tiếp (VD: "1 | Cà Phê Sữa Đá | 3 | 25,000 | 75,000" rồi dòng sau là "Máy")
      if (inItemsZone &&
          items.isNotEmpty &&
          !rawLine.contains('|') &&
          !isNonItemKeywordLine(norm) &&
          !RegExp(r'\d{1,3}[.,]\d{3}').hasMatch(cleanLine) &&
          RegExp(r'[a-zA-ZÀ-ỹ]').hasMatch(cleanLine) &&
          cleanLine.length <= 32) {
        final prev = items.removeLast();
        items.add(
          ReceiptItem(
            description: '${prev.description} $cleanLine'.trim(),
            quantity: prev.quantity,
            unitPrice: prev.unitPrice,
            amount: prev.amount,
            isInferred: prev.isInferred,
          ),
        );
        continue;
      }

      // Trích xuất các dòng tiền tổng kết
      if (!isIgnoredMoneyLine(norm)) {
        final moneyMatches = RegExp(
          r'(\d{1,3}(?:[.,]\d{3})+(?:[.,]\d{1,2})?)\s*(?:vnd|vnđ|đ|d)?\b',
          caseSensitive: false,
        ).allMatches(cleanLine).toList();
        if (moneyMatches.isNotEmpty) {
          final amountVal = parseAmountValue(moneyMatches.last.group(1));
          if (amountVal > 0) {
            if (norm.startsWith('tong tien') ||
                norm.startsWith('tong cong') ||
                norm.startsWith('tong thanh toan') ||
                norm.startsWith('grand total') ||
                norm == 'total') {
              primaryTotal = amountVal;
            } else if (norm.startsWith('thanh tien') ||
                norm.startsWith('tam tinh') ||
                norm.startsWith('subtotal')) {
              subtotal ??= amountVal;
              fallbackSubtotalTotal = amountVal;
            } else if (norm.startsWith('giam gia') ||
                norm.startsWith('chiet khau') ||
                norm.startsWith('khuyen mai')) {
              discount ??= amountVal;
            } else if (norm.startsWith('vat') || norm.startsWith('thue')) {
              tax ??= amountVal;
            }
          }
        }
      }
    }

    // Nếu mất phần đầu nhưng chân bill có dạng "Kang- Bạch Đằng Cảm ơn Quý Khách"
    if (merchant.isEmpty) {
      for (final line in rawLines) {
        final clean =
            line.replaceAll('|', ' ').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
        final m = RegExp(
          r'^(.+?)\s+(?:cảm\s*ơn|cam\s*on)\b',
          caseSensitive: false,
        ).firstMatch(clean);
        if (m != null) {
          final candidate = m.group(1)!.trim();
          if (candidate.length >= 2 && candidate.length <= 45) {
            merchant = cleanAndRestoreLocationPart(candidate).text;
            break;
          }
        }
      }
    }

    double resolvedTotal = primaryTotal > 0
        ? primaryTotal
        : (fallbackSubtotalTotal > 0 ? fallbackSubtotalTotal : 0.0);
    if (resolvedTotal <= 0 && items.isNotEmpty) {
      final itemsSum = items.fold<double>(0.0, (s, it) => s + it.amount);
      resolvedTotal =
          (itemsSum - (discount ?? 0.0) + (tax ?? 0.0)).clamp(0.0, double.infinity);
    }

    if (resolvedTotal <= 0 && items.isEmpty) {
      return null;
    }

    return ReceiptInfo(
      merchant: merchant,
      total: resolvedTotal,
      date: date,
      hasExplicitTime: hasExplicitTime,
      address: (address != null && address.isNotEmpty) ? address : null,
      items: items.isNotEmpty ? items : null,
      paymentMethod: paymentMethod,
      rawText: rawText,
      documentType: kReceiptDocTypeRetailPos,
      transactionType: 'expense',
      currency: 'VND',
      receiptNumber: receiptNumber,
      subtotal: subtotal,
      discount: discount,
      tax: tax,
      inferredFields: [inferredNote],
    );
  }

  static ReceiptItem? _tryParsePosItemRow(String rawLine, String normLine) {
    // 1. Dạng dòng ML Kit đã ghép cột bằng dấu '|'
    // VD: "1 | Cà Phê Sữa Đá | 3 | 25,000 | 75,000" hoặc "Cà Phê Sữa Đá | 2 | 50,000"
    if (rawLine.contains('|')) {
      final cells = rawLine
          .split('|')
          .map((c) => c.trim())
          .where((c) => c.isNotEmpty)
          .toList();
      if (cells.length >= 2) {
        var startIdx = 0;
        // Bỏ cột STT đầu dòng nếu là số nguyên nhỏ (1..99) và ô tiếp theo có chữ cái
        if (cells.length >= 3 &&
            RegExp(r'^\d{1,2}$').hasMatch(cells[0]) &&
            RegExp(r'[a-zA-ZÀ-ỹ]').hasMatch(cells[1])) {
          startIdx = 1;
        }
        final remaining = cells.sublist(startIdx);
        if (remaining.length >= 2 &&
            RegExp(r'[a-zA-ZÀ-ỹ]').hasMatch(remaining.first)) {
          final desc = restoreItemDescription(remaining.first).text;
          final tail = remaining.sublist(1);

          // Trường hợp 3 cột số: SL | Đơn giá | Thành tiền
          if (tail.length >= 3) {
            final qty = _parseNullableQuantity(tail[tail.length - 3]);
            final unit = _parseNullableAmount(tail[tail.length - 2]);
            final amt = _parseFlexibleAmount(tail.last);
            if (desc.isNotEmpty &&
                qty != null &&
                qty <= 999 &&
                unit != null &&
                amt >= 1000) {
              return ReceiptItem(
                description: desc,
                quantity: qty,
                unitPrice: unit,
                amount: amt,
              );
            }
          }

          // Trường hợp 2 cột số: (SL | Thành tiền) hoặc (Đơn giá | Thành tiền)
          if (tail.length == 2) {
            final firstNum = _parseNullableQuantity(tail[0]);
            final secondAmt = _parseFlexibleAmount(tail[1]);
            if (desc.isNotEmpty && secondAmt >= 1000) {
              if (firstNum != null &&
                  firstNum <= 200 &&
                  !RegExp(r'\d[.,]\d{3}').hasMatch(tail[0])) {
                return ReceiptItem(
                  description: desc,
                  quantity: firstNum,
                  amount: secondAmt,
                );
              }
              final unit = _parseNullableAmount(tail[0]);
              return ReceiptItem(
                description: desc,
                unitPrice: unit,
                amount: secondAmt,
              );
            }
          }

          // Trường hợp 1 cột số: Tên món | Thành tiền
          if (tail.length == 1 && RegExp(r'\d[.,]\d{3}').hasMatch(tail[0])) {
            final amt = _parseFlexibleAmount(tail[0]);
            if (desc.isNotEmpty && amt >= 1000) {
              return ReceiptItem(description: desc, amount: amt);
            }
          }
        }
      }
    }

    // 2. Dạng không có '|' nhưng trên 1 dòng: "[STT] <Tên món> <SL> <Đơn giá> <Thành tiền>"
    final inlineMatch = RegExp(
      r'^(?:\d{1,2}\s+)?([A-Za-zÀ-ỹ][A-Za-zÀ-ỹ0-9\s&\-\/\(\)+]{2,}?)\s+(\d{1,3})\s+(\d{1,3}(?:[.,]\d{3})+)\s+(\d{1,3}(?:[.,]\d{3})+)\s*(?:đ|d|vnd)?$',
      caseSensitive: false,
    ).firstMatch(rawLine.trim());
    if (inlineMatch != null) {
      final desc = restoreItemDescription(inlineMatch.group(1)!).text;
      final qty = _parseNullableQuantity(inlineMatch.group(2));
      final unit = _parseNullableAmount(inlineMatch.group(3));
      final amt = _parseFlexibleAmount(inlineMatch.group(4));
      if (desc.isNotEmpty && amt >= 1000) {
        return ReceiptItem(
          description: desc,
          quantity: qty,
          unitPrice: unit,
          amount: amt,
        );
      }
    }

    return null;
  }

  /// Xuất JSON đầy đủ phục vụ test/serialize nội bộ
  Map<String, dynamic> toJson() {
    return {
      'documentType': documentType,
      if (transactionType != null) 'transactionType': transactionType,
      'merchant': merchant,
      'total': total,
      'currency': currency,
      'date': date?.toIso8601String(),
      'hasExplicitTime': hasExplicitTime,
      if (taxId != null) 'taxId': taxId,
      if (address != null) 'address': address,
      if (receiptNumber != null) 'receiptNumber': receiptNumber,
      if (subtotal != null) 'subtotal': subtotal,
      if (discount != null) 'discount': discount,
      if (tax != null) 'tax': tax,
      if (serviceFee != null) 'serviceFee': serviceFee,
      if (paymentMethod != null) 'paymentMethod': paymentMethod,
      if (transferContent != null) 'transferContent': transferContent,
      if (transferSummary != null) 'transferSummary': transferSummary,
      if (counterpartyName != null) 'counterpartyName': counterpartyName,
      if (counterpartyAccount != null) 'counterpartyAccount': counterpartyAccount,
      if (counterpartyBank != null) 'counterpartyBank': counterpartyBank,
      if (suggestedCategory != null) 'suggestedCategory': suggestedCategory,
      if (rawText != null) 'rawText': rawText,
      'isLocationInferred': isLocationInferred,
      'inferredFields': inferredFields,
      'items': items?.map((e) => e.toJson()).toList(),
    };
  }

  /// Xuất dữ liệu gọn để lưu vào Firestore (`AppTransaction.receiptDetails`), không chứa `rawText`
  Map<String, dynamic> toTransactionMetadata() {
    return {
      'documentType': documentType,
      if (transactionType != null) 'transactionType': transactionType,
      'merchant': merchant,
      'total': total,
      'currency': currency,
      if (date != null) 'date': date!.toIso8601String(),
      'hasExplicitTime': hasExplicitTime,
      if (address != null && address!.isNotEmpty) 'address': address,
      if (receiptNumber != null && receiptNumber!.isNotEmpty)
        'receiptNumber': receiptNumber,
      if (subtotal != null && subtotal! > 0) 'subtotal': subtotal,
      if (discount != null && discount! > 0) 'discount': discount,
      if (tax != null && tax! > 0) 'tax': tax,
      if (serviceFee != null && serviceFee! > 0) 'serviceFee': serviceFee,
      if (paymentMethod != null && paymentMethod!.isNotEmpty)
        'paymentMethod': paymentMethod,
      if (transferContent != null && transferContent!.isNotEmpty)
        'transferContent': transferContent,
      if (transferSummary != null && transferSummary!.isNotEmpty)
        'transferSummary': transferSummary,
      if (counterpartyName != null && counterpartyName!.isNotEmpty)
        'counterpartyName': counterpartyName,
      if (counterpartyAccount != null && counterpartyAccount!.isNotEmpty)
        'counterpartyAccount': counterpartyAccount,
      if (counterpartyBank != null && counterpartyBank!.isNotEmpty)
        'counterpartyBank': counterpartyBank,
      if (items != null && items!.isNotEmpty)
        'items': items!.map((e) => e.toJson()).toList(),
    };
  }

  /// Tập hợp các chuỗi phục vụ tìm kiếm thông minh trong lịch sử giao dịch
  List<String> searchableTokens() {
    final tokens = <String>[
      if (merchant.trim().isNotEmpty) merchant.trim(),
      if (address != null && address!.trim().isNotEmpty) address!.trim(),
      if (receiptNumber != null && receiptNumber!.trim().isNotEmpty)
        receiptNumber!.trim(),
      if (transferContent != null && transferContent!.trim().isNotEmpty)
        transferContent!.trim(),
      if (transferSummary != null && transferSummary!.trim().isNotEmpty)
        transferSummary!.trim(),
      if (counterpartyName != null && counterpartyName!.trim().isNotEmpty)
        counterpartyName!.trim(),
      if (counterpartyAccount != null && counterpartyAccount!.trim().isNotEmpty)
        counterpartyAccount!.trim(),
      if (counterpartyBank != null && counterpartyBank!.trim().isNotEmpty)
        counterpartyBank!.trim(),
      if (items != null)
        for (final it in items!)
          if (it.description.trim().isNotEmpty) it.description.trim(),
    ];
    return tokens;
  }
}

class ReceiptItem {
  final String description;
  final double? quantity;
  final double? unitPrice;
  final double amount;
  final bool isInferred;

  ReceiptItem({
    required this.description,
    this.quantity,
    this.unitPrice,
    required this.amount,
    this.isInferred = false,
  });

  /// Kiểm tra tính nhất quán giữa Số lượng, Đơn giá và Thành tiền khi cả 3 trường đều có mặt
  bool get isPriceConsistent {
    if (quantity != null &&
        quantity! > 0 &&
        unitPrice != null &&
        unitPrice! > 0 &&
        amount > 0) {
      return ((quantity! * unitPrice!) - amount).abs() <= 1.0;
    }
    return true;
  }

  static String _formatQty(double q) {
    if (q == q.roundToDouble()) {
      return q.toInt().toString();
    }
    return q.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '');
  }

  /// Diễn giải dòng ghi chú linh hoạt dựa trên các trường thực tế có trên hóa đơn.
  /// Không ép buộc một mẫu cố định và không tự suy diễn trường bị thiếu.
  String formatNoteLine({String currency = 'VND'}) {
    final desc = description.trim();
    if (desc.isEmpty) return '';

    final isEn = LanguageController.isEnglish;
    final hasQty = quantity != null && quantity! > 0;
    final hasUnit = unitPrice != null && unitPrice! > 0;
    final hasAmt = amount > 0;

    String fmt(double v) => ReceiptInfo.formatAmountWithCurrency(v, currency);

    // 1. Có đầy đủ Số lượng, Đơn giá và Thành tiền
    if (hasQty && hasUnit && hasAmt) {
      final qtyStr = _formatQty(quantity!);
      final unitStr = fmt(unitPrice!);
      final amtStr = fmt(amount);

      if (isPriceConsistent) {
        return '$desc: $qtyStr x $unitStr = $amtStr';
      }
      return isEn
          ? '$desc (Qty: $qtyStr, unit: $unitStr, total: $amtStr)'
          : '$desc (SL: $qtyStr, đơn giá: $unitStr, tổng: $amtStr)';
    }

    // 2. Có Số lượng và Thành tiền (không có Đơn giá)
    if (hasQty && !hasUnit && hasAmt) {
      final qtyStr = _formatQty(quantity!);
      final amtStr = fmt(amount);
      return isEn
          ? '$desc (Qty: $qtyStr, total: $amtStr)'
          : '$desc (SL: $qtyStr, tổng: $amtStr)';
    }

    // 3. Có Số lượng và Đơn giá (chưa có Thành tiền)
    if (hasQty && hasUnit && !hasAmt) {
      final qtyStr = _formatQty(quantity!);
      final unitStr = fmt(unitPrice!);
      final computedTotal = quantity! * unitPrice!;
      final amtStr = fmt(computedTotal);
      return '$desc: $qtyStr x $unitStr = $amtStr';
    }

    // 4. Có Đơn giá và Thành tiền nhưng hóa đơn không ghi Số lượng
    if (!hasQty && hasUnit && hasAmt) {
      final amtStr = fmt(amount);
      if ((unitPrice! - amount).abs() <= 1.0) {
        return '$desc: $amtStr';
      }
      final unitStr = fmt(unitPrice!);
      return isEn
          ? '$desc (unit: $unitStr, total: $amtStr)'
          : '$desc (đơn giá: $unitStr, tổng: $amtStr)';
    }

    // 5. Chỉ có Tên mặt hàng và Thành tiền
    if (!hasQty && !hasUnit && hasAmt) {
      return '$desc: ${fmt(amount)}';
    }

    // 6. Chỉ có Tên mặt hàng và Số lượng (không có giá từng món)
    if (hasQty && !hasUnit && !hasAmt) {
      return isEn
          ? '$desc (Qty: ${_formatQty(quantity!)})'
          : '$desc (SL: ${_formatQty(quantity!)})';
    }

    // 7. Chỉ có Tên mặt hàng
    return desc;
  }

  factory ReceiptItem.fromJson(Map<String, dynamic> json) {
    final rawDesc = (json['description'] ?? json['name'] ?? '').toString();
    final restored = ReceiptInfo.restoreItemDescription(rawDesc);

    final qty = ReceiptInfo._parseNullableQuantity(
      json['quantity'] ?? json['qty'] ?? json['sl'],
    );
    final unitPrice = ReceiptInfo._parseNullableAmount(
      json['unitPrice'] ?? json['unit_price'] ?? json['price'],
    );
    var amount = ReceiptInfo._parseFlexibleAmount(
      json['amount'] ?? json['total'] ?? json['lineTotal'],
    );

    if (qty != null && qty > 0 && unitPrice != null && unitPrice > 0) {
      if (amount <= 0) {
        amount = qty * unitPrice;
      }
    }

    final inferredFlag = (json['isInferred'] == true) || restored.wasRestored;

    return ReceiptItem(
      description: restored.text,
      quantity: qty,
      unitPrice: unitPrice,
      amount: amount,
      isInferred: inferredFlag,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'description': description,
      if (quantity != null) 'quantity': quantity,
      if (unitPrice != null) 'unitPrice': unitPrice,
      'amount': amount,
      'isInferred': isInferred,
    };
  }
}
