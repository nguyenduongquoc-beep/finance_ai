import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../models/support_ticket_model.dart';
import '../../services/support_service.dart';
import '../../widgets/app_snackbar.dart';
import '../widgets/admin_governance_widgets.dart';

/// 3 trạng thái hiển thị gọn nhẹ trên Cổng Quản trị Web.
/// Ánh xạ an toàn mọi trạng thái chi tiết/cũ từ Firestore để không vỡ dữ liệu cũ:
/// - `new` -> Mới
/// - `in_progress`, `replied`, `waiting_for_user` -> Đang xử lý
/// - `resolved`, `closed` (gồm cả dữ liệu cũ `closed_unresolved`) -> Đã giải quyết
enum _AdminSupportStage {
  newTicket('new', 'Mới', AdminColors.sky, AdminColors.skySoftBg),
  inProgress(
    'in_progress',
    'Đang xử lý',
    AdminColors.blue,
    AdminColors.blueSoftBg,
  ),
  resolved(
    'resolved',
    'Đã giải quyết',
    AdminColors.emerald,
    AdminColors.emeraldSoftBg,
  );

  final String code;
  final String label;
  final Color color;
  final Color backgroundColor;

  const _AdminSupportStage(
    this.code,
    this.label,
    this.color,
    this.backgroundColor,
  );

  static _AdminSupportStage fromTicketStatus(SupportTicketStatus status) {
    switch (status) {
      case SupportTicketStatus.newTicket:
        return _AdminSupportStage.newTicket;
      case SupportTicketStatus.inProgress:
      case SupportTicketStatus.replied:
      case SupportTicketStatus.waitingForUser:
        return _AdminSupportStage.inProgress;
      case SupportTicketStatus.resolved:
      case SupportTicketStatus.closed:
        return _AdminSupportStage.resolved;
    }
  }
}

/// Kiểu sắp xếp danh sách vé hỗ trợ cho Admin Helpdesk.
enum _AdminSupportSortOrder {
  latestUpdated('Mới cập nhật nhất'),
  needsActionFirst('Chưa đọc & Mới lên đầu');

  final String label;
  const _AdminSupportSortOrder(this.label);
}

/// Phân nhóm nghiệp vụ cho bộ mẫu Trả lời nhanh (toàn bộ nghiệp vụ thực tế của Finance AI).
enum _QuickReplyGroup {
  intake(
    'intake',
    'Tiếp nhận & Kết thúc',
    Icons.mark_chat_read_outlined,
    AdminColors.blue,
    AdminColors.blueSoftBg,
  ),
  walletTx(
    'wallet_tx',
    'Ví, Giao dịch & Danh mục',
    Icons.account_balance_wallet_outlined,
    AdminColors.sky,
    AdminColors.skySoftBg,
  ),
  ocr(
    'ocr',
    'Quét hóa đơn OCR',
    Icons.document_scanner_outlined,
    AdminColors.indigo,
    AdminColors.indigoSoftBg,
  ),
  budgetPlan(
    'budget_plan',
    'Ngân sách & Kế hoạch tháng',
    Icons.pie_chart_outline_rounded,
    AdminColors.emerald,
    AdminColors.emeraldSoftBg,
  ),
  goalRecurring(
    'goal_recurring',
    'Mục tiêu & Lịch định kỳ',
    Icons.savings_outlined,
    AdminColors.amber,
    AdminColors.amberSoftBg,
  ),
  aiReport(
    'ai_report',
    'Trợ lý AI & Xuất báo cáo',
    Icons.auto_awesome_outlined,
    AdminColors.blue,
    AdminColors.blueSoftBg,
  ),
  accountSecurity(
    'account_security',
    'Tài khoản, Đồng bộ & Bảo mật',
    Icons.verified_user_outlined,
    AdminColors.crimson,
    AdminColors.crimsonSoftBg,
  );

  final String code;
  final String label;
  final IconData icon;
  final Color color;
  final Color backgroundColor;

  const _QuickReplyGroup(
    this.code,
    this.label,
    this.icon,
    this.color,
    this.backgroundColor,
  );

  /// Nhóm gợi ý ưu tiên theo loại yêu cầu của người dùng.
  static List<_QuickReplyGroup> suggestedForCategory(SupportCategory category) {
    switch (category) {
      case SupportCategory.bugReport:
        return const [
          _QuickReplyGroup.intake,
          _QuickReplyGroup.ocr,
          _QuickReplyGroup.accountSecurity,
        ];
      case SupportCategory.financialAdvisory:
        return const [
          _QuickReplyGroup.budgetPlan,
          _QuickReplyGroup.goalRecurring,
          _QuickReplyGroup.aiReport,
        ];
      case SupportCategory.appGuide:
        return const [
          _QuickReplyGroup.walletTx,
          _QuickReplyGroup.ocr,
          _QuickReplyGroup.budgetPlan,
          _QuickReplyGroup.goalRecurring,
          _QuickReplyGroup.aiReport,
        ];
      case SupportCategory.other:
        return const [
          _QuickReplyGroup.intake,
          _QuickReplyGroup.accountSecurity,
        ];
    }
  }
}

/// Bộ mẫu trả lời nhanh tĩnh bao phủ toàn bộ nghiệp vụ thực tế của Finance AI
/// (0 lượt đọc Firestore, không CRUD thừa). Khi chọn sẽ điền vào ô soạn thảo
/// để Admin chỉnh sửa/kiểm tra trước khi bấm Gửi phản hồi.
class _QuickReplyPreset {
  final String id;
  final _QuickReplyGroup group;
  final String label;
  final String content;
  final bool suggestsMoreInfo;

  const _QuickReplyPreset({
    required this.id,
    required this.group,
    required this.label,
    required this.content,
    this.suggestsMoreInfo = false,
  });

  static const List<_QuickReplyPreset> all = [
    // 1. Tiếp nhận & Kết thúc
    _QuickReplyPreset(
      id: 'ack',
      group: _QuickReplyGroup.intake,
      label: 'Tiếp nhận yêu cầu',
      content:
          'Chào bạn, đội ngũ hỗ trợ Finance AI đã tiếp nhận yêu cầu và đang kiểm tra giúp bạn.',
    ),
    _QuickReplyPreset(
      id: 'ask_info',
      group: _QuickReplyGroup.intake,
      label: 'Hỏi thêm thông tin lỗi',
      content:
          'Bạn vui lòng mô tả rõ hơn thao tác gặp lỗi, màn hình đang mở và thời điểm phát sinh để mình hỗ trợ nhanh hơn nhé.',
      suggestsMoreInfo: true,
    ),
    _QuickReplyPreset(
      id: 'ask_opt_in_summary',
      group: _QuickReplyGroup.intake,
      label: 'Mời chia sẻ tóm tắt tài chính (Opt-in)',
      content:
          'Để bảo vệ quyền riêng tư Zero-Knowledge, Admin không xem trực tiếp ví hay giao dịch của bạn. Nếu cần tư vấn sát hơn theo số liệu tháng, bạn có thể tạo yêu cầu Tư vấn mới và bật tùy chọn chia sẻ tóm tắt thu chi hoặc nhắn các con số tổng quan tại đây nhé.',
      suggestsMoreInfo: true,
    ),
    _QuickReplyPreset(
      id: 'confirm_done',
      group: _QuickReplyGroup.intake,
      label: 'Xác nhận đã xử lý xong',
      content:
          'Vấn đề của bạn đã được xử lý xong. Nếu không còn vướng mắc nào khác, mình xin phép đánh dấu yêu cầu này là Đã giải quyết nhé.',
    ),
    _QuickReplyPreset(
      id: 'rating_reminder',
      group: _QuickReplyGroup.intake,
      label: 'Mời đánh giá hỗ trợ',
      content:
          'Cảm ơn bạn đã sử dụng Finance AI. Khi yêu cầu ở trạng thái Đã giải quyết, bạn có thể gửi đánh giá mức độ hài lòng trực tiếp trong màn hình chi tiết yêu cầu để giúp đội ngũ cải thiện tốt hơn.',
    ),

    // 2. Ví, Giao dịch & Danh mục
    _QuickReplyPreset(
      id: 'wallet_balance',
      group: _QuickReplyGroup.walletTx,
      label: 'Quản lý Ví & Số dư',
      content:
          'Bạn vào mục Quản lý > Quản lý Ví để tạo thêm ví (Tiền mặt, Ngân hàng, Ví điện tử...), chỉnh sửa tên hoặc điều chỉnh số dư ban đầu. Mọi giao dịch thu/chi mới đều tự động cộng hoặc trừ trực tiếp vào ví bạn đã chọn.',
    ),
    _QuickReplyPreset(
      id: 'tx_add_edit',
      group: _QuickReplyGroup.walletTx,
      label: 'Ghi chép, sửa & xóa giao dịch',
      content:
          'Để ghi thu/chi mới bạn bấm nút (+) trên Trang chủ hoặc Lịch sử giao dịch. Nếu cần sửa số tiền, đổi ví hoặc đổi danh mục cho giao dịch cũ, bạn chỉ cần chạm vào giao dịch đó để chỉnh sửa hoặc xóa — số dư ví liên quan sẽ tự động cân đối lại chính xác.',
    ),
    _QuickReplyPreset(
      id: 'category_guide',
      group: _QuickReplyGroup.walletTx,
      label: 'Danh mục mặc định & Tự tạo',
      content:
          'Finance AI cung cấp sẵn các danh mục hệ thống (chia rõ Chi thiết yếu, Chi linh hoạt và Thu nhập). Bạn có thể vào Quản lý > Quản lý Danh mục để thêm danh mục riêng, đổi biểu tượng/màu sắc hoặc phân loại Thiết yếu cho chuẩn với thói quen chi tiêu.',
    ),

    // 3. Quét hóa đơn OCR
    _QuickReplyPreset(
      id: 'ocr_guide',
      group: _QuickReplyGroup.ocr,
      label: 'Hướng dẫn quét hóa đơn OCR',
      content:
          'Với tính năng quét hóa đơn OCR, bạn lưu ý chụp ở nơi đủ sáng và giữ hóa đơn phẳng để hệ thống nhận diện chính xác nhất.',
    ),
    _QuickReplyPreset(
      id: 'ocr_edit_before_save',
      group: _QuickReplyGroup.ocr,
      label: 'Kiểm tra & sửa kết quả OCR',
      content:
          'Sau khi quét OCR bằng camera hoặc ảnh thư viện, hệ thống sẽ tự điền số tiền, ngày và gợi ý danh mục vào màn hình Thêm giao dịch. Bạn luôn có thể chỉnh sửa lại số tiền, ghi chú, ví thanh toán và danh mục trước khi bấm Lưu giao dịch nhé.',
    ),

    // 4. Ngân sách & Kế hoạch tháng
    _QuickReplyPreset(
      id: 'budget_guide',
      group: _QuickReplyGroup.budgetPlan,
      label: 'Thiết lập Ngân sách tháng',
      content:
          'Bạn vào mục Quản lý > Quản lý Ngân sách, chọn tháng và danh mục chi tiêu cần kiểm soát để đặt hạn mức. Ứng dụng sẽ tự tính phần trăm đã dùng từ các giao dịch trong tháng và cảnh báo sớm khi gần vượt hoặc vượt ngân sách.',
    ),
    _QuickReplyPreset(
      id: 'monthly_plan_guide',
      group: _QuickReplyGroup.budgetPlan,
      label: 'Kế hoạch tài chính tháng (50/30/20)',
      content:
          'Trong màn Phân tích AI (AI Insight), bạn có thể cập nhật Thu nhập dự kiến hàng tháng và thiết lập Kế hoạch tài chính tháng để hệ thống phân bổ tỷ lệ Chi thiết yếu / Chi linh hoạt / Tiết kiệm, từ đó theo dõi độ lệch thực tế theo từng ngày.',
    ),

    // 5. Mục tiêu & Lịch định kỳ
    _QuickReplyPreset(
      id: 'saving_goal_guide',
      group: _QuickReplyGroup.goalRecurring,
      label: 'Mục tiêu tiết kiệm & Nạp tiền',
      content:
          'Bạn vào mục Quản lý > Mục tiêu tiết kiệm để tạo mục tiêu mới (số tiền đích và hạn hoàn thành). Khi bấm Nạp thêm tiền vào mục tiêu và chọn ví nguồn, hệ thống sẽ tự ghi nhận tiến độ tích lũy và cập nhật số dư ví tương ứng.',
    ),
    _QuickReplyPreset(
      id: 'recurring_guide',
      group: _QuickReplyGroup.goalRecurring,
      label: 'Giao dịch định kỳ & Nhắc lịch',
      content:
          'Bạn vào mục Quản lý > Giao dịch định kỳ để cài đặt các khoản lặp (Hàng ngày, Hàng tuần, Hàng tháng, Hàng năm) kèm giờ nhắc và ví áp dụng. Hãy kiểm tra lại trạng thái "Đang bật" của lịch và cấp quyền Thông báo cho ứng dụng trên thiết bị để nhận nhắc hạn đúng giờ.',
    ),

    // 6. Trợ lý AI & Xuất báo cáo
    _QuickReplyPreset(
      id: 'ai_insight_guide',
      group: _QuickReplyGroup.aiReport,
      label: 'AI Insight & Điểm sức khỏe tài chính',
      content:
          'Màn Phân tích AI (AI Insight) tính toán trực tiếp từ giao dịch, ngân sách, mục tiêu và ví thực tế của bạn theo nguyên tắc chuẩn xác (Deterministic-First): chấm điểm sức khỏe tài chính, phân tích 50/30/20, dự báo chi tiêu cuối tháng và gợi ý tiết kiệm.',
    ),
    _QuickReplyPreset(
      id: 'ai_chat_guide',
      group: _QuickReplyGroup.aiReport,
      label: 'Hỏi đáp với Trợ lý AI Chat',
      content:
          'Bạn có thể mở Trợ lý AI để hỏi về dòng tiền tháng này, danh mục chi nhiều nhất hoặc xin gợi ý cân đối chi tiêu. Nếu AI phản hồi chậm, vui lòng kiểm tra kết nối Internet hoặc thử gửi lại sau ít giây nhé.',
    ),
    _QuickReplyPreset(
      id: 'export_pdf_csv',
      group: _QuickReplyGroup.aiReport,
      label: 'Xuất Báo cáo PDF & File CSV',
      content:
          'Bạn vào màn Báo cáo tài chính (AI Report), ở góc trên bên phải chọn biểu tượng xuất file để tải Báo cáo tổng hợp dạng PDF hoặc Xuất bảng kê giao dịch dạng CSV, sau đó lưu về máy hoặc chia sẻ qua ứng dụng khác.',
    ),

    // 7. Tài khoản, Đồng bộ & Bảo mật
    _QuickReplyPreset(
      id: 'account_sync',
      group: _QuickReplyGroup.accountSecurity,
      label: 'Đồng bộ dữ liệu & Sự cố mạng',
      content:
          'Nếu dữ liệu chưa cập nhật ngay, bạn vui lòng kiểm tra kết nối Wi-Fi/4G, kéo xuống để làm mới màn hình hoặc thoát hẳn ứng dụng rồi mở lại đúng tài khoản đã đăng nhập.',
    ),
    _QuickReplyPreset(
      id: 'auth_password_google',
      group: _QuickReplyGroup.accountSecurity,
      label: 'Đăng nhập Google & Quên mật khẩu',
      content:
          'Nếu bạn đăng ký bằng Email/Mật khẩu và quên mật khẩu, hãy dùng tính năng "Quên mật khẩu" ở màn Đăng nhập để nhận email đặt lại. Với tài khoản đăng nhập trực tiếp bằng Google, bạn không cần mật khẩu riêng và quản lý bảo mật thông qua tài khoản Google của mình trong mục Hồ sơ > Bảo mật tài khoản.',
    ),
    _QuickReplyPreset(
      id: 'self_delete_guide',
      group: _QuickReplyGroup.accountSecurity,
      label: 'Hướng dẫn tự Xóa tài khoản an toàn',
      content:
          'Nếu muốn xóa vĩnh viễn tài khoản, bạn vào Hồ sơ > Bảo mật tài khoản > Xóa tài khoản và thực hiện xác thực lại theo hướng dẫn. Hệ thống sẽ dọn sạch toàn bộ ví, giao dịch, ngân sách, mục tiêu, kế hoạch và lịch sử chat AI của bạn trước khi xóa tài khoản.',
    ),
    _QuickReplyPreset(
      id: 'account_lock_policy',
      group: _QuickReplyGroup.accountSecurity,
      label: 'Giải thích trạng thái Khóa tài khoản',
      content:
          'Tài khoản có thể tạm khóa khi phát hiện truy cập bất thường, vi phạm điều khoản hoặc theo yêu cầu từ chủ tài khoản. Nếu bạn cần xác minh để mở khóa lại, vui lòng cung cấp email đăng ký và mô tả thời điểm gặp thông báo khóa giúp mình nhé.',
      suggestsMoreInfo: true,
    ),
  ];
}

/// Màn hình Trung tâm Tư vấn & Hỗ trợ CSKH trên Admin Web Portal (Firebase Spark).
/// - Đồng bộ trực tiếp với `support_tickets` & `support_tickets/{id}/messages` qua Firestore Rules.
/// - Bộ lọc 3 tầng logic: Tìm kiếm + 3 Trạng thái + Nhóm yêu cầu + Chỉ Chưa đọc + Sắp xếp ưu tiên.
/// - Chọn Mẫu trả lời nhanh qua Nút mở Bảng chọn phân nhóm đầy đủ nghiệp vụ dự án.
class AdminSupportCenterView extends StatefulWidget {
  final SupportService supportService;
  final String currentAdminUid;
  final String currentAdminName;
  final String? initialTicketId;
  final VoidCallback? onInitialTicketHandled;

  const AdminSupportCenterView({
    super.key,
    required this.supportService,
    required this.currentAdminUid,
    required this.currentAdminName,
    this.initialTicketId,
    this.onInitialTicketHandled,
  });

  @override
  State<AdminSupportCenterView> createState() => _AdminSupportCenterViewState();
}

class _AdminSupportCenterViewState extends State<AdminSupportCenterView> {
  static const int _pageSize = 30;

  final _searchCtrl = TextEditingController();
  final _replyCtrl = TextEditingController();
  final _replyFocusNode = FocusNode();
  final _msgScrollCtrl = ScrollController();

  int _limit = _pageSize;
  String _searchQuery = '';
  _AdminSupportStage? _stageFilter;
  SupportCategory? _categoryFilter;
  bool _unreadOnlyFilter = false;
  _AdminSupportSortOrder _sortOrder = _AdminSupportSortOrder.latestUpdated;
  bool _requestMoreInfo = false;

  late Stream<List<SupportTicket>> _ticketsStream;
  String? _selectedTicketId;
  Stream<SupportTicket?>? _selectedTicketStream;
  Stream<List<SupportMessage>>? _selectedMessagesStream;

  // Lưu bộ đếm từ luồng không lọc server để giữ số liệu ổn định khi chuyển tab/nhóm
  bool _hasCachedUnfilteredCounts = false;
  int _cachedAllCount = 0;
  int _cachedInProgressCount = 0;
  int _cachedResolvedCount = 0;

  bool _isSubmitting = false;
  String? _markingReadTicketId;

  @override
  void initState() {
    super.initState();
    _ticketsStream = _buildTicketsStream();
    final initialId = widget.initialTicketId?.trim();
    if (initialId != null && initialId.isNotEmpty) {
      _applyInitialTicketSelection(initialId);
    }
  }

  @override
  void didUpdateWidget(covariant AdminSupportCenterView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextId = widget.initialTicketId?.trim();
    if (nextId != null &&
        nextId.isNotEmpty &&
        nextId != oldWidget.initialTicketId?.trim()) {
      _applyInitialTicketSelection(nextId);
    }
  }

  void _applyInitialTicketSelection(String ticketId) {
    _selectedTicketId = ticketId;
    _selectedTicketStream = widget.supportService.streamTicketById(ticketId);
    _selectedMessagesStream =
        widget.supportService.streamTicketMessages(ticketId);
    _markReadByAdmin(ticketId);
    if (widget.onInitialTicketHandled != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onInitialTicketHandled?.call();
      });
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _replyCtrl.dispose();
    _replyFocusNode.dispose();
    _msgScrollCtrl.dispose();
    super.dispose();
  }

  Stream<List<SupportTicket>> _buildTicketsStream() {
    // Tận dụng các composite index trong `firestore.indexes.json`:
    // `(status, updatedAt)`, `(category, updatedAt)`, `(category, status, updatedAt)`
    return widget.supportService.streamAdminTickets(
      statusFilter: _stageFilter == _AdminSupportStage.newTicket
          ? SupportTicketStatus.newTicket
          : null,
      categoryFilter: _categoryFilter,
      limit: _limit,
    );
  }

  void _onStageChanged(_AdminSupportStage? nextStage) {
    final prevWasNew = _stageFilter == _AdminSupportStage.newTicket;
    final nextIsNew = nextStage == _AdminSupportStage.newTicket;
    setState(() {
      _stageFilter = nextStage;
      if (prevWasNew != nextIsNew) {
        _limit = _pageSize;
        _ticketsStream = _buildTicketsStream();
      }
    });
  }

  void _onCategoryChanged(SupportCategory? nextCategory) {
    if (_categoryFilter == nextCategory) return;
    setState(() {
      _categoryFilter = nextCategory;
      _limit = _pageSize;
      _ticketsStream = _buildTicketsStream();
    });
  }

  void _resetAllFilters() {
    final needsStreamRebuild =
        _stageFilter == _AdminSupportStage.newTicket || _categoryFilter != null;
    _searchCtrl.clear();
    setState(() {
      _searchQuery = '';
      _stageFilter = null;
      _categoryFilter = null;
      _unreadOnlyFilter = false;
      _sortOrder = _AdminSupportSortOrder.latestUpdated;
      if (needsStreamRebuild) {
        _limit = _pageSize;
        _ticketsStream = _buildTicketsStream();
      }
    });
  }

  void _loadMore() {
    setState(() {
      _limit += _pageSize;
      _ticketsStream = _buildTicketsStream();
    });
  }

  void _refreshTickets() {
    setState(() {
      _ticketsStream = _buildTicketsStream();
    });
  }

  void _selectTicket(SupportTicket ticket) {
    if (_selectedTicketId != ticket.ticketId) {
      setState(() {
        _selectedTicketId = ticket.ticketId;
        _requestMoreInfo = false;
        _selectedTicketStream =
            widget.supportService.streamTicketById(ticket.ticketId);
        _selectedMessagesStream =
            widget.supportService.streamTicketMessages(ticket.ticketId);
      });
    }
    if (ticket.unreadByAdmin) {
      _markReadByAdmin(ticket.ticketId);
    }
  }

  void _openTicketById(String ticketId) {
    final cleanId = ticketId.trim();
    if (cleanId.isEmpty) return;
    setState(() {
      _selectedTicketId = cleanId;
      _requestMoreInfo = false;
      _selectedTicketStream = widget.supportService.streamTicketById(cleanId);
      _selectedMessagesStream =
          widget.supportService.streamTicketMessages(cleanId);
    });
    _markReadByAdmin(cleanId);
  }

  Future<void> _markReadByAdmin(String ticketId) async {
    if (_markingReadTicketId == ticketId) return;
    _markingReadTicketId = ticketId;
    try {
      await widget.supportService.markTicketReadByAdmin(ticketId);
    } catch (_) {
      // Bỏ qua lỗi mạng nhẹ khi đánh dấu đã đọc
    } finally {
      if (_markingReadTicketId == ticketId) {
        _markingReadTicketId = null;
      }
    }
  }

  Future<void> _handleClaim(SupportTicket ticket) async {
    if (_isSubmitting) return;
    setState(() => _isSubmitting = true);
    try {
      await widget.supportService.claimTicketByAdmin(
        ticket: ticket,
        adminUid: widget.currentAdminUid,
        adminName: widget.currentAdminName,
      );
      if (!mounted) return;
      AppSnackbar.show(context, 'Đã tiếp nhận yêu cầu ${ticket.ticketCode}.');
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, formatAdminErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleReply(SupportTicket ticket) async {
    final text = _replyCtrl.text.trim();
    if (text.isEmpty || _isSubmitting || !ticket.status.canAdminReply) return;

    setState(() => _isSubmitting = true);
    try {
      await widget.supportService.sendAdminReply(
        ticket: ticket,
        adminUid: widget.currentAdminUid,
        adminName: widget.currentAdminName,
        body: text,
        requestMoreInfo: _requestMoreInfo,
      );
      if (!mounted) return;
      _replyCtrl.clear();
      setState(() => _requestMoreInfo = false);
      AppSnackbar.show(context, 'Đã gửi phản hồi tới người dùng.');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_msgScrollCtrl.hasClients) {
          _msgScrollCtrl.animateTo(
            _msgScrollCtrl.position.maxScrollExtent + 80,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, formatAdminErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _openQuickReplyPicker(SupportTicket currentTicket) async {
    if (_isSubmitting || !currentTicket.status.canAdminReply) return;
    final selected = await showDialog<_QuickReplyPreset>(
      context: context,
      builder: (_) => _QuickReplyPickerDialog(ticket: currentTicket),
    );
    if (selected == null || !mounted) return;
    _insertQuickReply(selected);
  }

  void _insertQuickReply(_QuickReplyPreset preset) {
    final existing = _replyCtrl.text;
    final nextText = existing.trim().isEmpty
        ? preset.content
        : '${existing.trimRight()}\n${preset.content}';
    final clamped = nextText.length > SupportTicket.kMaxMessageLength
        ? nextText.substring(0, SupportTicket.kMaxMessageLength)
        : nextText;
    _replyCtrl.value = TextEditingValue(
      text: clamped,
      selection: TextSelection.collapsed(offset: clamped.length),
    );
    if (preset.suggestsMoreInfo && !_requestMoreInfo) {
      setState(() => _requestMoreInfo = true);
    }
    _replyFocusNode.requestFocus();
  }

  Future<void> _handleReopenResolved(SupportTicket ticket) async {
    if (_isSubmitting || !ticket.status.canAdminReopenResolved) return;
    setState(() => _isSubmitting = true);
    try {
      await widget.supportService.reopenResolvedTicketByAdmin(
        ticket: ticket,
        adminUid: widget.currentAdminUid,
        adminName: widget.currentAdminName,
      );
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Đã mở lại xử lý yêu cầu ${ticket.ticketCode}.',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, formatAdminErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleMarkResolved(SupportTicket ticket) async {
    if (_isSubmitting || !ticket.status.canAdminMarkResolved) return;
    setState(() => _isSubmitting = true);
    try {
      await widget.supportService.markResolvedByAdmin(
        ticket: ticket,
        adminUid: widget.currentAdminUid,
        adminName: widget.currentAdminName,
      );
      if (!mounted) return;
      AppSnackbar.show(
        context,
        'Đã đánh dấu ${ticket.ticketCode} là Đã giải quyết.',
      );
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, formatAdminErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleCloseResolved(SupportTicket ticket) async {
    if (_isSubmitting || !ticket.status.canAdminCloseResolved) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Xác nhận đóng yêu cầu'),
        content: Text(
          'Sau khi đóng yêu cầu ${ticket.ticketCode}, cuộc hội thoại sẽ kết thúc hoàn toàn và không thể gửi thêm tin nhắn.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const ValueKey('admin_support_confirm_close_btn'),
            style: FilledButton.styleFrom(backgroundColor: AdminColors.crimson),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Đóng yêu cầu'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isSubmitting = true);
    try {
      await widget.supportService.closeResolvedTicketByAdmin(
        ticket: ticket,
        adminUid: widget.currentAdminUid,
        adminName: widget.currentAdminName,
      );
      if (!mounted) return;
      AppSnackbar.show(context, 'Đã đóng yêu cầu ${ticket.ticketCode}.');
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(context, formatAdminErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  List<SupportTicket> _filterAndSortTickets(List<SupportTicket> tickets) {
    final q = _searchQuery.trim().toLowerCase();
    final filtered = tickets.where((t) {
      if (_stageFilter != null &&
          _AdminSupportStage.fromTicketStatus(t.status) != _stageFilter) {
        return false;
      }
      if (_categoryFilter != null && t.category != _categoryFilter) {
        return false;
      }
      if (_unreadOnlyFilter && !t.unreadByAdmin) {
        return false;
      }
      if (q.isNotEmpty) {
        final match = t.ticketCode.toLowerCase().contains(q) ||
            t.title.toLowerCase().contains(q) ||
            t.userName.toLowerCase().contains(q) ||
            t.userEmail.toLowerCase().contains(q) ||
            t.lastMessagePreview.toLowerCase().contains(q);
        if (!match) return false;
      }
      return true;
    }).toList();

    if (_sortOrder == _AdminSupportSortOrder.needsActionFirst) {
      filtered.sort((a, b) {
        if (a.unreadByAdmin != b.unreadByAdmin) {
          return a.unreadByAdmin ? -1 : 1;
        }
        final aIsNew = a.status == SupportTicketStatus.newTicket;
        final bIsNew = b.status == SupportTicketStatus.newTicket;
        if (aIsNew != bIsNew) {
          return aIsNew ? -1 : 1;
        }
        final aNeedsAdmin = a.status.needsAdminAction;
        final bNeedsAdmin = b.status.needsAdminAction;
        if (aNeedsAdmin != bNeedsAdmin) {
          return aNeedsAdmin ? -1 : 1;
        }
        return b.updatedAt.compareTo(a.updatedAt);
      });
    } else {
      filtered.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    }

    return filtered;
  }

  SupportTicket? _resolveSelectedTicket(List<SupportTicket> allTickets) {
    if (_selectedTicketId == null) return null;
    for (final t in allTickets) {
      if (t.ticketId == _selectedTicketId) return t;
    }
    return null;
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _stageFilter != null ||
      _categoryFilter != null ||
      _unreadOnlyFilter ||
      _sortOrder != _AdminSupportSortOrder.latestUpdated;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SupportTicket>>(
      stream: _ticketsStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: AdminColors.blue),
          );
        }
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(24),
            child: AdminErrorStateCard(
              error: snapshot.error!,
              onRetry: _refreshTickets,
            ),
          );
        }

        final allTickets = snapshot.data ?? const <SupportTicket>[];
        final isServerFilteredNew =
            _stageFilter == _AdminSupportStage.newTicket;
        final isServerFilteredCategory = _categoryFilter != null;
        if (!isServerFilteredNew && !isServerFilteredCategory) {
          _hasCachedUnfilteredCounts = true;
          _cachedAllCount = allTickets.length;
          _cachedInProgressCount = allTickets
              .where((t) =>
                  _AdminSupportStage.fromTicketStatus(t.status) ==
                  _AdminSupportStage.inProgress)
              .length;
          _cachedResolvedCount = allTickets
              .where((t) =>
                  _AdminSupportStage.fromTicketStatus(t.status) ==
                  _AdminSupportStage.resolved)
              .length;
        }

        final filteredTickets = _filterAndSortTickets(allTickets);
        final listMatchedSelected = _resolveSelectedTicket(allTickets);
        final hasMore = allTickets.length >= _limit;
        final unreadCountInView =
            allTickets.where((t) => t.unreadByAdmin).length;
        final newCountInView = allTickets
            .where((t) =>
                _AdminSupportStage.fromTicketStatus(t.status) ==
                _AdminSupportStage.newTicket)
            .length;

        return StreamBuilder<SupportTicket?>(
          stream: _selectedTicketStream,
          initialData: listMatchedSelected,
          builder: (context, selectedSnap) {
            final selectedTicket =
                selectedSnap.data ?? listMatchedSelected;

            // Tự động tắt `unreadByAdmin` khi ticket đang mở nhận tin nhắn mới từ User theo thời gian thực
            if (selectedTicket != null && selectedTicket.unreadByAdmin) {
              final ticketIdToMark = selectedTicket.ticketId;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _selectedTicketId == ticketIdToMark) {
                  _markReadByAdmin(ticketIdToMark);
                }
              });
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 900;
                final isCompactHeight = constraints.maxHeight < 520;
                final pad = isCompactHeight ? 10.0 : 20.0;

                final listPane = _SupportTicketListPane(
                  allTickets: allTickets,
                  filteredTickets: filteredTickets,
                  selectedTicketId: selectedTicket?.ticketId,
                  stageFilter: _stageFilter,
                  categoryFilter: _categoryFilter,
                  unreadOnlyFilter: _unreadOnlyFilter,
                  sortOrder: _sortOrder,
                  unreadCountInView: unreadCountInView,
                  isServerFilteredNew: isServerFilteredNew,
                  isServerFilteredCategory: isServerFilteredCategory,
                  cachedAllCount:
                      _hasCachedUnfilteredCounts ? _cachedAllCount : null,
                  cachedInProgressCount: _hasCachedUnfilteredCounts
                      ? _cachedInProgressCount
                      : null,
                  cachedResolvedCount:
                      _hasCachedUnfilteredCounts ? _cachedResolvedCount : null,
                  searchController: _searchCtrl,
                  hasMore: hasMore,
                  hasActiveFilters: _hasActiveFilters,
                  isCompact: isCompactHeight,
                  onSearchChanged: (v) => setState(() => _searchQuery = v),
                  onStageChanged: _onStageChanged,
                  onCategoryChanged: _onCategoryChanged,
                  onUnreadOnlyChanged: (v) =>
                      setState(() => _unreadOnlyFilter = v),
                  onSortChanged: (s) => setState(() => _sortOrder = s),
                  onResetFilters: _resetAllFilters,
                  onRefresh: _refreshTickets,
                  onSelectTicket: _selectTicket,
                  onLoadMore: _loadMore,
                );

                final conversationPane = _SupportConversationPane(
                  ticket: selectedTicket,
                  messagesStream: _selectedMessagesStream,
                  replyController: _replyCtrl,
                  replyFocusNode: _replyFocusNode,
                  scrollController: _msgScrollCtrl,
                  isSubmitting: _isSubmitting,
                  isCompactHeight: isCompactHeight,
                  showBackButton: !isWide,
                  requestMoreInfo: _requestMoreInfo,
                  unreadTicketsCount: unreadCountInView,
                  newTicketsCount: newCountInView,
                  onBack: () => setState(() {
                    _selectedTicketId = null;
                    _selectedTicketStream = null;
                    _selectedMessagesStream = null;
                    _requestMoreInfo = false;
                  }),
                  onClaim: selectedTicket == null
                      ? null
                      : () => _handleClaim(selectedTicket),
                  onSendReply: selectedTicket == null
                      ? null
                      : () => _handleReply(selectedTicket),
                  onOpenQuickReplyPicker: selectedTicket == null
                      ? null
                      : () => _openQuickReplyPicker(selectedTicket),
                  onRequestMoreInfoChanged: (val) =>
                      setState(() => _requestMoreInfo = val),
                  onOpenRelatedTicket: (relatedId) =>
                      _openTicketById(relatedId),
                  onMarkResolved: selectedTicket == null
                      ? null
                      : () => _handleMarkResolved(selectedTicket),
                  onReopenResolved: selectedTicket == null
                      ? null
                      : () => _handleReopenResolved(selectedTicket),
                  onCloseResolved: selectedTicket == null
                      ? null
                      : () => _handleCloseResolved(selectedTicket),
                );

                return Padding(
                  padding: EdgeInsets.all(pad),
                  child: isWide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(width: 380, child: listPane),
                            const SizedBox(width: 16),
                            Expanded(child: conversationPane),
                          ],
                        )
                      : (selectedTicket == null ? listPane : conversationPane),
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Khung bên trái: Tìm kiếm, bộ lọc logic (Trạng thái · Nhóm · Chưa đọc · Sắp xếp) và danh sách vé hỗ trợ.
class _SupportTicketListPane extends StatelessWidget {
  final List<SupportTicket> allTickets;
  final List<SupportTicket> filteredTickets;
  final String? selectedTicketId;
  final _AdminSupportStage? stageFilter;
  final SupportCategory? categoryFilter;
  final bool unreadOnlyFilter;
  final _AdminSupportSortOrder sortOrder;
  final int unreadCountInView;
  final bool isServerFilteredNew;
  final bool isServerFilteredCategory;
  final int? cachedAllCount;
  final int? cachedInProgressCount;
  final int? cachedResolvedCount;
  final TextEditingController searchController;
  final bool hasMore;
  final bool hasActiveFilters;
  final bool isCompact;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<_AdminSupportStage?> onStageChanged;
  final ValueChanged<SupportCategory?> onCategoryChanged;
  final ValueChanged<bool> onUnreadOnlyChanged;
  final ValueChanged<_AdminSupportSortOrder> onSortChanged;
  final VoidCallback onResetFilters;
  final VoidCallback onRefresh;
  final ValueChanged<SupportTicket> onSelectTicket;
  final VoidCallback onLoadMore;

  const _SupportTicketListPane({
    required this.allTickets,
    required this.filteredTickets,
    required this.selectedTicketId,
    required this.stageFilter,
    required this.categoryFilter,
    required this.unreadOnlyFilter,
    required this.sortOrder,
    required this.unreadCountInView,
    required this.isServerFilteredNew,
    required this.isServerFilteredCategory,
    this.cachedAllCount,
    this.cachedInProgressCount,
    this.cachedResolvedCount,
    required this.searchController,
    required this.hasMore,
    required this.hasActiveFilters,
    required this.isCompact,
    required this.onSearchChanged,
    required this.onStageChanged,
    required this.onCategoryChanged,
    required this.onUnreadOnlyChanged,
    required this.onSortChanged,
    required this.onResetFilters,
    required this.onRefresh,
    required this.onSelectTicket,
    required this.onLoadMore,
  });

  int _countForStage(_AdminSupportStage stage) {
    return allTickets
        .where((t) => _AdminSupportStage.fromTicketStatus(t.status) == stage)
        .length;
  }

  @override
  Widget build(BuildContext context) {
    final newCount = isServerFilteredNew
        ? allTickets.length
        : _countForStage(_AdminSupportStage.newTicket);
    final useCached = isServerFilteredNew && !isServerFilteredCategory;
    final allCount = useCached
        ? cachedAllCount
        : (isServerFilteredNew ? null : allTickets.length);
    final inProgressCount = useCached
        ? cachedInProgressCount
        : (isServerFilteredNew
            ? null
            : _countForStage(_AdminSupportStage.inProgress));
    final resolvedCount = useCached
        ? cachedResolvedCount
        : (isServerFilteredNew
            ? null
            : _countForStage(_AdminSupportStage.resolved));

    return Container(
      decoration: AdminColors.elevatedCard(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.all(isCompact ? 10 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Hàng 1: Tìm kiếm + Làm mới
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('admin_support_search_input'),
                        controller: searchController,
                        onChanged: onSearchChanged,
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: AdminColors.inkPrimary,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Tìm mã vé, tiêu đề, email, nội dung...',
                          hintStyle: GoogleFonts.inter(
                            fontSize: 12.5,
                            color: AdminColors.inkMuted,
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 18,
                            color: AdminColors.inkSecondary,
                          ),
                          isDense: true,
                          filled: true,
                          fillColor: AdminColors.subtleSurface,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 9,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: AdminColors.cardBorder,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: const BorderSide(
                              color: AdminColors.blue,
                              width: 1.4,
                            ),
                          ),
                          suffixIcon: searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(
                                    Icons.clear_rounded,
                                    size: 17,
                                  ),
                                  onPressed: () {
                                    searchController.clear();
                                    onSearchChanged('');
                                  },
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: 'Làm mới danh sách',
                      child: InkWell(
                        key: const ValueKey('admin_support_refresh_btn'),
                        borderRadius: BorderRadius.circular(10),
                        onTap: onRefresh,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AdminColors.subtleSurface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AdminColors.cardBorder),
                          ),
                          child: const Icon(
                            Icons.refresh_rounded,
                            size: 18,
                            color: AdminColors.blue,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: isCompact ? 8 : 10),

                // Hàng 2: 3 Trạng thái chính + Tất cả
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildFilterChip(
                      key: const ValueKey('admin_support_status_chip_all'),
                      label: allCount != null ? 'Tất cả ($allCount)' : 'Tất cả',
                      selected: stageFilter == null,
                      onTap: () => onStageChanged(null),
                    ),
                    _buildFilterChip(
                      key: const ValueKey('admin_support_status_chip_new'),
                      label: 'Mới ($newCount)',
                      selected: stageFilter == _AdminSupportStage.newTicket,
                      onTap: () => onStageChanged(_AdminSupportStage.newTicket),
                    ),
                    _buildFilterChip(
                      key: const ValueKey(
                        'admin_support_status_chip_in_progress',
                      ),
                      label: inProgressCount != null
                          ? 'Đang xử lý ($inProgressCount)'
                          : 'Đang xử lý',
                      selected: stageFilter == _AdminSupportStage.inProgress,
                      onTap: () =>
                          onStageChanged(_AdminSupportStage.inProgress),
                    ),
                    _buildFilterChip(
                      key: const ValueKey('admin_support_status_chip_resolved'),
                      label: resolvedCount != null
                          ? 'Đã giải quyết ($resolvedCount)'
                          : 'Đã giải quyết',
                      selected: stageFilter == _AdminSupportStage.resolved,
                      onTap: () => onStageChanged(_AdminSupportStage.resolved),
                    ),
                  ],
                ),
                SizedBox(height: isCompact ? 6 : 8),

                // Hàng 3: Bộ lọc nhóm yêu cầu + Chưa đọc + Sắp xếp logic
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      height: 30,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: categoryFilter != null
                            ? AdminColors.blueSoftBg
                            : AdminColors.subtleSurface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: categoryFilter != null
                              ? AdminColors.blue
                              : AdminColors.cardBorder,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<SupportCategory?>(
                          key: const ValueKey('admin_support_category_filter'),
                          value: categoryFilter,
                          isDense: true,
                          borderRadius: BorderRadius.circular(10),
                          dropdownColor: Colors.white,
                          icon: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 16,
                            color: categoryFilter != null
                                ? AdminColors.blue
                                : AdminColors.inkSecondary,
                          ),
                          style: GoogleFonts.inter(
                            fontSize: 11.5,
                            fontWeight: categoryFilter != null
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: categoryFilter != null
                                ? AdminColors.blue
                                : AdminColors.inkPrimary,
                          ),
                          items: const [
                            DropdownMenuItem<SupportCategory?>(
                              value: null,
                              child: Text('Nhóm: Tất cả'),
                            ),
                            DropdownMenuItem<SupportCategory?>(
                              value: SupportCategory.appGuide,
                              child: Text('Hướng dẫn sử dụng'),
                            ),
                            DropdownMenuItem<SupportCategory?>(
                              value: SupportCategory.bugReport,
                              child: Text('Báo lỗi / Sự cố'),
                            ),
                            DropdownMenuItem<SupportCategory?>(
                              value: SupportCategory.financialAdvisory,
                              child: Text('Tư vấn tài chính'),
                            ),
                            DropdownMenuItem<SupportCategory?>(
                              value: SupportCategory.other,
                              child: Text('Nội dung khác'),
                            ),
                          ],
                          onChanged: onCategoryChanged,
                        ),
                      ),
                    ),
                    FilterChip(
                      key: const ValueKey('admin_support_unread_filter'),
                      label: Text(
                        'Chưa đọc ($unreadCountInView)',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: unreadOnlyFilter
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: unreadOnlyFilter
                              ? AdminColors.crimson
                              : AdminColors.inkSecondary,
                        ),
                      ),
                      selected: unreadOnlyFilter,
                      onSelected: onUnreadOnlyChanged,
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      selectedColor: AdminColors.crimsonSoftBg,
                      backgroundColor: AdminColors.subtleSurface,
                      side: BorderSide(
                        color: unreadOnlyFilter
                            ? AdminColors.crimson
                            : AdminColors.cardBorder,
                      ),
                    ),
                    PopupMenuButton<_AdminSupportSortOrder>(
                      key: const ValueKey('admin_support_sort_menu'),
                      tooltip: 'Sắp xếp danh sách',
                      color: Colors.white,
                      initialValue: sortOrder,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: const BorderSide(color: AdminColors.cardBorder),
                      ),
                      onSelected: onSortChanged,
                      itemBuilder: (_) => [
                        for (final opt in _AdminSupportSortOrder.values)
                          PopupMenuItem<_AdminSupportSortOrder>(
                            value: opt,
                            child: Row(
                              children: [
                                Icon(
                                  sortOrder == opt
                                      ? Icons.check_circle_rounded
                                      : Icons.radio_button_unchecked_rounded,
                                  size: 16,
                                  color: sortOrder == opt
                                      ? AdminColors.blue
                                      : AdminColors.inkMuted,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  opt.label,
                                  style: GoogleFonts.inter(
                                    fontSize: 12.5,
                                    fontWeight: sortOrder == opt
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: AdminColors.inkPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      child: Container(
                        height: 30,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: sortOrder ==
                                  _AdminSupportSortOrder.needsActionFirst
                              ? AdminColors.blueSoftBg
                              : AdminColors.subtleSurface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: sortOrder ==
                                    _AdminSupportSortOrder.needsActionFirst
                                ? AdminColors.blue
                                : AdminColors.cardBorder,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.swap_vert_rounded,
                              size: 15,
                              color: sortOrder ==
                                      _AdminSupportSortOrder.needsActionFirst
                                  ? AdminColors.blue
                                  : AdminColors.inkSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              sortOrder ==
                                      _AdminSupportSortOrder.needsActionFirst
                                  ? 'Ưu tiên chưa đọc'
                                  : 'Mới nhất',
                              style: GoogleFonts.inter(
                                fontSize: 11.5,
                                fontWeight: sortOrder ==
                                        _AdminSupportSortOrder.needsActionFirst
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: sortOrder ==
                                        _AdminSupportSortOrder.needsActionFirst
                                    ? AdminColors.blue
                                    : AdminColors.inkSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AdminColors.cardBorder),
          Expanded(
            child: filteredTickets.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.inbox_outlined,
                            size: 34,
                            color: AdminColors.inkMuted,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Không có yêu cầu hỗ trợ nào phù hợp.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.inter(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AdminColors.inkSecondary,
                            ),
                          ),
                          if (hasActiveFilters) ...[
                            const SizedBox(height: 10),
                            TextButton.icon(
                              key: const ValueKey(
                                'admin_support_reset_filters_btn',
                              ),
                              onPressed: onResetFilters,
                              icon: const Icon(
                                Icons.filter_alt_off_outlined,
                                size: 16,
                              ),
                              label: const Text('Đặt lại bộ lọc'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: filteredTickets.length + (hasMore ? 1 : 0),
                    separatorBuilder: (_, __) => const Divider(
                      height: 1,
                      color: AdminColors.cardBorder,
                    ),
                    itemBuilder: (context, index) {
                      if (index == filteredTickets.length) {
                        return Padding(
                          padding: const EdgeInsets.all(10),
                          child: OutlinedButton(
                            onPressed: onLoadMore,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AdminColors.blue,
                              side: const BorderSide(
                                color: AdminColors.cardBorder,
                              ),
                            ),
                            child: const Text('Tải thêm yêu cầu'),
                          ),
                        );
                      }
                      final ticket = filteredTickets[index];
                      return _SupportTicketTile(
                        ticket: ticket,
                        isSelected: ticket.ticketId == selectedTicketId,
                        onTap: () => onSelectTicket(ticket),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return ChoiceChip(
      key: key,
      label: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 11.5,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? AdminColors.blue : AdminColors.inkSecondary,
        ),
      ),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selectedColor: AdminColors.blueSoftBg,
      backgroundColor: AdminColors.subtleSurface,
      side: BorderSide(
        color: selected ? AdminColors.blue : AdminColors.cardBorder,
      ),
    );
  }
}

/// Một dòng vé hỗ trợ gọn gàng trong danh sách bên trái.
class _SupportTicketTile extends StatelessWidget {
  final SupportTicket ticket;
  final bool isSelected;
  final VoidCallback onTap;

  const _SupportTicketTile({
    required this.ticket,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final stage = _AdminSupportStage.fromTicketStatus(ticket.status);
    final timeStr = DateFormat('dd/MM HH:mm').format(ticket.updatedAt.toLocal());

    return Material(
      color: isSelected
          ? AdminColors.blueSoftBg.withValues(alpha: 0.72)
          : Colors.transparent,
      child: InkWell(
        key: ValueKey('admin_ticket_row_${ticket.ticketId}'),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: isSelected ? AdminColors.blue : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (ticket.unreadByAdmin) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AdminColors.crimson,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      ticket.ticketCode,
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AdminColors.inkSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StageBadge(stage: stage, isClosed: ticket.isClosed),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                ticket.title,
                style: GoogleFonts.inter(
                  fontSize: 13.5,
                  fontWeight:
                      ticket.unreadByAdmin ? FontWeight.w700 : FontWeight.w600,
                  color: AdminColors.inkPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 3),
              Text(
                ticket.lastMessagePreview.isNotEmpty
                    ? ticket.lastMessagePreview
                    : ticket.description,
                style: GoogleFonts.inter(
                  fontSize: 12,
                  color: AdminColors.inkSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _CategoryBadge(category: ticket.category, compact: true),
                  if (ticket.status == SupportTicketStatus.waitingForUser)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AdminColors.amberSoftBg,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        'Chờ user bổ sung',
                        style: GoogleFonts.inter(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AdminColors.amber,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      ticket.userEmail.isNotEmpty
                          ? '${ticket.userName} · ${ticket.userEmail}'
                          : ticket.userName,
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        color: AdminColors.inkMuted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    timeStr,
                    style: GoogleFonts.inter(
                      fontSize: 11,
                      color: AdminColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Khung bên phải: Chi tiết vé, nút chuyển trạng thái, chat 2 chiều Realtime & nút chọn Trả lời nhanh.
class _SupportConversationPane extends StatelessWidget {
  final SupportTicket? ticket;
  final Stream<List<SupportMessage>>? messagesStream;
  final TextEditingController replyController;
  final FocusNode replyFocusNode;
  final ScrollController scrollController;
  final bool isSubmitting;
  final bool isCompactHeight;
  final bool showBackButton;
  final bool requestMoreInfo;
  final int unreadTicketsCount;
  final int newTicketsCount;
  final VoidCallback onBack;
  final VoidCallback? onClaim;
  final VoidCallback? onSendReply;
  final VoidCallback? onOpenQuickReplyPicker;
  final ValueChanged<bool> onRequestMoreInfoChanged;
  final ValueChanged<String> onOpenRelatedTicket;
  final VoidCallback? onMarkResolved;
  final VoidCallback? onReopenResolved;
  final VoidCallback? onCloseResolved;

  const _SupportConversationPane({
    required this.ticket,
    required this.messagesStream,
    required this.replyController,
    required this.replyFocusNode,
    required this.scrollController,
    required this.isSubmitting,
    required this.isCompactHeight,
    required this.showBackButton,
    required this.requestMoreInfo,
    required this.unreadTicketsCount,
    required this.newTicketsCount,
    required this.onBack,
    required this.onRequestMoreInfoChanged,
    required this.onOpenRelatedTicket,
    this.onClaim,
    this.onSendReply,
    this.onOpenQuickReplyPicker,
    this.onMarkResolved,
    this.onReopenResolved,
    this.onCloseResolved,
  });

  @override
  Widget build(BuildContext context) {
    if (ticket == null) {
      return Container(
        decoration: AdminColors.elevatedCard(radius: 16),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: const BoxDecoration(
                      color: AdminColors.blueSoftBg,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.support_agent_rounded,
                      size: 30,
                      color: AdminColors.blue,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Chọn một yêu cầu hỗ trợ để xử lý',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.inkPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Sử dụng bộ lọc bên trái theo trạng thái, nhóm nghiệp vụ hoặc tin chưa đọc để nhanh chóng phản hồi người dùng.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: AdminColors.inkSecondary,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      _EmptySummaryPill(
                        icon: Icons.mark_email_unread_outlined,
                        color: AdminColors.crimson,
                        backgroundColor: AdminColors.crimsonSoftBg,
                        label: '$unreadTicketsCount tin chưa đọc',
                      ),
                      _EmptySummaryPill(
                        icon: Icons.fiber_new_rounded,
                        color: AdminColors.sky,
                        backgroundColor: AdminColors.skySoftBg,
                        label: '$newTicketsCount yêu cầu mới',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final current = ticket!;
    final stage = _AdminSupportStage.fromTicketStatus(current.status);

    return Container(
      decoration: AdminColors.elevatedCard(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildHeader(current, stage),
          const Divider(height: 1, color: AdminColors.cardBorder),
          Expanded(
            child: StreamBuilder<List<SupportMessage>>(
              stream: messagesStream,
              builder: (context, msgSnap) {
                if (msgSnap.connectionState == ConnectionState.waiting &&
                    !msgSnap.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: AdminColors.blue),
                  );
                }
                if (msgSnap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(16),
                    child: AdminErrorStateCard(error: msgSnap.error!),
                  );
                }
                final messages = msgSnap.data ?? const <SupportMessage>[];
                if (messages.isEmpty) {
                  return Center(
                    child: Text(
                      'Chưa có tin nhắn trong yêu cầu này.',
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: AdminColors.inkSecondary,
                      ),
                    ),
                  );
                }
                return ListView.separated(
                  controller: scrollController,
                  padding: EdgeInsets.all(isCompactHeight ? 10 : 16),
                  itemCount: messages.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, idx) =>
                      _SupportMessageBubble(message: messages[idx]),
                );
              },
            ),
          ),
          const Divider(height: 1, color: AdminColors.cardBorder),
          _buildReplyBar(current),
        ],
      ),
    );
  }

  Widget _buildHeader(SupportTicket current, _AdminSupportStage stage) {
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: isCompactHeight ? 104 : 230),
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isCompactHeight ? 12 : 18,
          vertical: isCompactHeight ? 8 : 14,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (showBackButton) ...[
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(
                      Icons.arrow_back_rounded,
                      size: 20,
                      color: AdminColors.inkPrimary,
                    ),
                    tooltip: 'Quay lại danh sách',
                    onPressed: onBack,
                  ),
                  const SizedBox(width: 4),
                ],
                Expanded(
                  child: Text(
                    '${current.ticketCode} · ${current.title}',
                    style: GoogleFonts.inter(
                      fontSize: isCompactHeight ? 13.5 : 15,
                      fontWeight: FontWeight.w700,
                      color: AdminColors.inkPrimary,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                _StageBadge(stage: stage, isClosed: current.isClosed),
              ],
            ),
            const SizedBox(height: 5),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${current.userName}${current.userEmail.isNotEmpty ? ' (${current.userEmail})' : ''}',
                  style: GoogleFonts.inter(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AdminColors.inkPrimary,
                  ),
                ),
                _CategoryBadge(category: current.category, compact: false),
                if (current.userImpact != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: current.userImpact == SupportUserImpact.blocking ||
                              current.userImpact == SupportUserImpact.high
                          ? AdminColors.amberSoftBg
                          : AdminColors.subtleSurface,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AdminColors.cardBorder),
                    ),
                    child: Text(
                      'Mức ảnh hưởng: ${current.userImpact!.viLabel}',
                      style: GoogleFonts.inter(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: current.userImpact == SupportUserImpact.blocking ||
                                current.userImpact == SupportUserImpact.high
                            ? AdminColors.amber
                            : AdminColors.inkSecondary,
                      ),
                    ),
                  ),
                if (current.assignedAdminName != null &&
                    current.assignedAdminName!.isNotEmpty)
                  Text(
                    '· Phụ trách: ${current.assignedAdminName}',
                    style: GoogleFonts.inter(
                      fontSize: 12,
                      color: AdminColors.inkSecondary,
                    ),
                  ),
              ],
            ),
            if (current.relatedTicketId != null &&
                current.relatedTicketCode != null) ...[
              const SizedBox(height: 6),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => onOpenRelatedTicket(current.relatedTicketId!),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AdminColors.blueSoftBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.link_rounded,
                        size: 14,
                        color: AdminColors.blue,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        'Tham chiếu yêu cầu cũ: ${current.relatedTicketCode}',
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AdminColors.blue,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (current.hasRating) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AdminColors.amberSoftBg.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AdminColors.amber.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  current.ratingComment != null &&
                          current.ratingComment!.isNotEmpty
                      ? 'Đánh giá từ người dùng: ★ ${current.ratingScore}/5 · "${current.ratingComment}"'
                      : 'Đánh giá từ người dùng: ★ ${current.ratingScore}/5',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AdminColors.inkPrimary,
                  ),
                ),
              ),
            ],
            if (current.sharedContext != null &&
                current.sharedContext!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AdminColors.subtleSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AdminColors.cardBorder),
                ),
                child: Text(
                  'Thông tin người dùng chủ động chia sẻ:\n${current.sharedContext!}',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: AdminColors.inkPrimary,
                    height: 1.35,
                  ),
                ),
              ),
            ],
            if (current.technicalInfo != null) ...[
              const SizedBox(height: 6),
              Container(
                key: const ValueKey('admin_support_tech_info'),
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: AdminColors.subtleSurface,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AdminColors.cardBorder),
                ),
                child: Text(
                  'Thiết bị: ${current.technicalInfo!.summaryLine}',
                  style: GoogleFonts.inter(
                    fontSize: 11.5,
                    color: AdminColors.inkSecondary,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (current.status == SupportTicketStatus.newTicket)
                  OutlinedButton.icon(
                    key: const ValueKey('admin_support_claim_btn'),
                    onPressed: isSubmitting ? null : onClaim,
                    icon: const Icon(Icons.assignment_ind_outlined, size: 16),
                    label: const Text('Tiếp nhận xử lý'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AdminColors.blue,
                      side: const BorderSide(color: AdminColors.blue),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                if (current.status.canAdminMarkResolved)
                  FilledButton.icon(
                    key: const ValueKey('admin_support_resolve_btn'),
                    onPressed: isSubmitting ? null : onMarkResolved,
                    icon: const Icon(
                      Icons.check_circle_outline_rounded,
                      size: 16,
                    ),
                    label: const Text('Đánh dấu đã giải quyết'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AdminColors.emerald,
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
                if (current.status.canAdminCloseResolved)
                  OutlinedButton.icon(
                    key: const ValueKey('admin_support_close_btn'),
                    onPressed: isSubmitting ? null : onCloseResolved,
                    icon: const Icon(Icons.lock_outline_rounded, size: 16),
                    label: const Text('Đóng yêu cầu'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AdminColors.crimson,
                      side: const BorderSide(color: AdminColors.crimson),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickReplyToolbar() {
    return Container(
      key: const ValueKey('admin_support_quick_replies_bar'),
      padding: EdgeInsets.only(
        left: isCompactHeight ? 10 : 14,
        right: isCompactHeight ? 10 : 14,
        top: isCompactHeight ? 6 : 8,
        bottom: isCompactHeight ? 2 : 4,
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.tonalIcon(
            key: const ValueKey('admin_support_quick_reply_picker_btn'),
            onPressed: isSubmitting ? null : onOpenQuickReplyPicker,
            style: FilledButton.styleFrom(
              backgroundColor: AdminColors.blueSoftBg,
              foregroundColor: AdminColors.blue,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
                side: BorderSide(
                  color: AdminColors.blue.withValues(alpha: 0.25),
                ),
              ),
            ),
            icon: const Icon(Icons.bolt_rounded, size: 16),
            label: Text(
              'Trả lời nhanh (${_QuickReplyPreset.all.length} mẫu)',
              style: GoogleFonts.inter(
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          FilterChip(
            key: const ValueKey('admin_support_request_more_info_toggle'),
            label: Text(
              'Yêu cầu user bổ sung thông tin',
              style: GoogleFonts.inter(
                fontSize: 11.5,
                fontWeight:
                    requestMoreInfo ? FontWeight.w700 : FontWeight.w500,
                color: requestMoreInfo
                    ? AdminColors.amber
                    : AdminColors.inkSecondary,
              ),
            ),
            selected: requestMoreInfo,
            onSelected: isSubmitting ? null : onRequestMoreInfoChanged,
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            selectedColor: AdminColors.amberSoftBg,
            backgroundColor: AdminColors.subtleSurface,
            checkmarkColor: AdminColors.amber,
            side: BorderSide(
              color: requestMoreInfo
                  ? AdminColors.amber
                  : AdminColors.cardBorder,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReplyBar(SupportTicket current) {
    if (current.isClosed) {
      return Container(
        key: const ValueKey('admin_support_closed_banner'),
        padding: EdgeInsets.symmetric(
          horizontal: isCompactHeight ? 12 : 16,
          vertical: isCompactHeight ? 10 : 12,
        ),
        color: AdminColors.subtleSurface,
        child: Row(
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              size: 16,
              color: AdminColors.inkSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Yêu cầu đã được đóng — không thể gửi thêm tin nhắn.',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  color: AdminColors.inkSecondary,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!current.status.canAdminReply) {
      return Container(
        key: const ValueKey('admin_support_resolved_banner'),
        padding: EdgeInsets.symmetric(
          horizontal: isCompactHeight ? 12 : 16,
          vertical: isCompactHeight ? 8 : 11,
        ),
        color: AdminColors.emeraldSoftBg,
        child: Row(
          children: [
            const Icon(
              Icons.check_circle_outline_rounded,
              size: 16,
              color: AdminColors.emerald,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Yêu cầu này đã được giải quyết.',
                style: GoogleFonts.inter(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AdminColors.inkPrimary,
                ),
              ),
            ),
            if (current.status.canAdminReopenResolved) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const ValueKey('admin_support_reopen_btn'),
                onPressed: isSubmitting ? null : onReopenResolved,
                icon: const Icon(Icons.replay_rounded, size: 15),
                label: const Text('Mở lại xử lý'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AdminColors.blue,
                  side: const BorderSide(color: AdminColors.blue),
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildQuickReplyToolbar(),
        Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isCompactHeight ? 10 : 14,
            vertical: isCompactHeight ? 6 : 12,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('admin_support_reply_input'),
                  controller: replyController,
                  focusNode: replyFocusNode,
                  minLines: 1,
                  maxLines: isCompactHeight ? 2 : 4,
                  maxLength: SupportTicket.kMaxMessageLength,
                  style: GoogleFonts.inter(
                    fontSize: 13,
                    color: AdminColors.inkPrimary,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Nhập nội dung phản hồi cho người dùng...',
                    hintStyle: GoogleFonts.inter(
                      fontSize: 12.5,
                      color: AdminColors.inkMuted,
                    ),
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: AdminColors.subtleSurface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide:
                          const BorderSide(color: AdminColors.cardBorder),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: AdminColors.blue,
                        width: 1.4,
                      ),
                    ),
                  ),
                  onSubmitted: (_) {
                    if (!isSubmitting && onSendReply != null) {
                      onSendReply!();
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                key: const ValueKey('admin_support_send_reply_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: AdminColors.blue,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: isSubmitting ? null : onSendReply,
                icon: isSubmitting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 16),
                label: const Text('Gửi phản hồi'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Bảng chọn Mẫu Trả lời nhanh phân nhóm đầy đủ nghiệp vụ Finance AI.
/// Chỉ điền nội dung vào khung nhập khi Admin chọn, tuyệt đối không tự gửi ngay.
class _QuickReplyPickerDialog extends StatefulWidget {
  final SupportTicket ticket;

  const _QuickReplyPickerDialog({required this.ticket});

  @override
  State<_QuickReplyPickerDialog> createState() =>
      _QuickReplyPickerDialogState();
}

class _QuickReplyPickerDialogState extends State<_QuickReplyPickerDialog> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _QuickReplyGroup? _selectedGroup;
  bool _onlySuggestedForTicket = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suggestedGroups =
        _QuickReplyGroup.suggestedForCategory(widget.ticket.category);
    final q = _searchQuery.trim().toLowerCase();

    final filteredPresets = _QuickReplyPreset.all.where((p) {
      if (_onlySuggestedForTicket && !suggestedGroups.contains(p.group)) {
        return false;
      }
      if (_selectedGroup != null && p.group != _selectedGroup) {
        return false;
      }
      if (q.isNotEmpty) {
        return p.label.toLowerCase().contains(q) ||
            p.content.toLowerCase().contains(q) ||
            p.group.label.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    final isCompactDialogHeight = MediaQuery.sizeOf(context).height < 540;

    return Dialog(
      key: const ValueKey('admin_support_quick_reply_dialog'),
      insetPadding: isCompactDialogHeight
          ? const EdgeInsets.symmetric(horizontal: 24, vertical: 14)
          : const EdgeInsets.symmetric(horizontal: 40, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      backgroundColor: Colors.white,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 640),
        child: Padding(
          padding: EdgeInsets.all(isCompactDialogHeight ? 14 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: isCompactDialogHeight ? 32 : 38,
                    height: isCompactDialogHeight ? 32 : 38,
                    decoration: BoxDecoration(
                      color: AdminColors.blueSoftBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.bolt_rounded,
                      color: AdminColors.blue,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chọn mẫu trả lời nhanh · Finance AI',
                          style: GoogleFonts.inter(
                            fontSize: isCompactDialogHeight ? 14.5 : 16,
                            fontWeight: FontWeight.w700,
                            color: AdminColors.inkPrimary,
                          ),
                        ),
                        if (!isCompactDialogHeight)
                          Text(
                            'Chọn mẫu phù hợp để chèn vào ô soạn thảo (bạn có thể chỉnh sửa trước khi gửi).',
                            style: GoogleFonts.inter(
                              fontSize: 12,
                              color: AdminColors.inkSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    tooltip: 'Đóng',
                    onPressed: () => Navigator.of(context).pop(null),
                  ),
                ],
              ),
              SizedBox(height: isCompactDialogHeight ? 8 : 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('admin_support_quick_reply_search'),
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText:
                            'Tìm mẫu theo từ khóa (VD: OCR, ví, ngân sách, AI, định kỳ, mật khẩu...)...',
                        hintStyle: GoogleFonts.inter(
                          fontSize: 12.5,
                          color: AdminColors.inkMuted,
                        ),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                        filled: true,
                        fillColor: AdminColors.subtleSurface,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide:
                              const BorderSide(color: AdminColors.cardBorder),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(
                            color: AdminColors.blue,
                            width: 1.4,
                          ),
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 17),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilterChip(
                    key: const ValueKey('admin_support_quick_reply_suggested'),
                    label: Text(
                      'Gợi ý cho vé này',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: _onlySuggestedForTicket
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _onlySuggestedForTicket
                            ? AdminColors.blue
                            : AdminColors.inkSecondary,
                      ),
                    ),
                    selected: _onlySuggestedForTicket,
                    onSelected: (v) =>
                        setState(() => _onlySuggestedForTicket = v),
                    visualDensity: VisualDensity.compact,
                    selectedColor: AdminColors.blueSoftBg,
                    backgroundColor: AdminColors.subtleSurface,
                    checkmarkColor: AdminColors.blue,
                    side: BorderSide(
                      color: _onlySuggestedForTicket
                          ? AdminColors.blue
                          : AdminColors.cardBorder,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ChoiceChip(
                    key: const ValueKey('admin_support_qr_group_all'),
                    label: Text(
                      'Tất cả (${_QuickReplyPreset.all.length})',
                      style: GoogleFonts.inter(
                        fontSize: 11.5,
                        fontWeight: _selectedGroup == null
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: _selectedGroup == null
                            ? AdminColors.blue
                            : AdminColors.inkSecondary,
                      ),
                    ),
                    selected: _selectedGroup == null,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _selectedGroup = null),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    selectedColor: AdminColors.blueSoftBg,
                    backgroundColor: AdminColors.subtleSurface,
                    side: BorderSide(
                      color: _selectedGroup == null
                          ? AdminColors.blue
                          : AdminColors.cardBorder,
                    ),
                  ),
                  for (final group in _QuickReplyGroup.values)
                    ChoiceChip(
                      key: ValueKey('admin_support_qr_group_${group.code}'),
                      label: Text(
                        group.label,
                        style: GoogleFonts.inter(
                          fontSize: 11.5,
                          fontWeight: _selectedGroup == group
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _selectedGroup == group
                              ? group.color
                              : AdminColors.inkSecondary,
                        ),
                      ),
                      selected: _selectedGroup == group,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _selectedGroup = group),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      selectedColor: group.backgroundColor,
                      backgroundColor: AdminColors.subtleSurface,
                      side: BorderSide(
                        color: _selectedGroup == group
                            ? group.color
                            : AdminColors.cardBorder,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: AdminColors.cardBorder),
              const SizedBox(height: 10),
              Expanded(
                child: filteredPresets.isEmpty
                    ? Center(
                        child: Text(
                          'Không tìm thấy mẫu câu phù hợp với từ khóa hiện tại.',
                          style: GoogleFonts.inter(
                            fontSize: 13,
                            color: AdminColors.inkSecondary,
                          ),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filteredPresets.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final preset = filteredPresets[index];
                          final g = preset.group;
                          return Material(
                            color: AdminColors.subtleSurface,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              key: ValueKey(
                                'admin_support_quick_reply_${preset.id}',
                              ),
                              borderRadius: BorderRadius.circular(12),
                              hoverColor:
                                  AdminColors.blueSoftBg.withValues(alpha: 0.7),
                              onTap: () => Navigator.of(context).pop(preset),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AdminColors.cardBorder,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 26,
                                          height: 26,
                                          decoration: BoxDecoration(
                                            color: g.backgroundColor,
                                            borderRadius:
                                                BorderRadius.circular(7),
                                          ),
                                          child: Icon(
                                            g.icon,
                                            size: 15,
                                            color: g.color,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            preset.label,
                                            style: GoogleFonts.inter(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w700,
                                              color: AdminColors.inkPrimary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: g.backgroundColor,
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            g.label,
                                            style: GoogleFonts.inter(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w600,
                                              color: g.color,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      preset.content,
                                      style: GoogleFonts.inter(
                                        fontSize: 12.5,
                                        color: AdminColors.inkSecondary,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SupportMessageBubble extends StatelessWidget {
  final SupportMessage message;

  const _SupportMessageBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final timeStr =
        DateFormat('dd/MM HH:mm').format(message.createdAt.toLocal());

    final isSystem = message.senderRole == SupportSenderRole.system ||
        message.messageType == SupportMessageType.statusChange;

    if (isSystem) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AdminColors.subtleSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AdminColors.cardBorder),
          ),
          child: Text(
            '${message.body} · $timeStr',
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 11.5,
              color: AdminColors.inkSecondary,
            ),
          ),
        ),
      );
    }

    final isAdmin = message.senderRole == SupportSenderRole.admin;
    final isRequestInfo = message.messageType == SupportMessageType.requestInfo;

    return Align(
      alignment: isAdmin ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: isAdmin
                ? (isRequestInfo
                    ? AdminColors.amberSoftBg.withValues(alpha: 0.7)
                    : AdminColors.blueSoftBg)
                : AdminColors.subtleSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isAdmin
                  ? (isRequestInfo
                      ? AdminColors.amber.withValues(alpha: 0.35)
                      : AdminColors.blue.withValues(alpha: 0.25))
                  : AdminColors.cardBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    isAdmin
                        ? '${message.senderDisplayName} (Admin)'
                        : message.senderDisplayName,
                    style: GoogleFonts.inter(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isAdmin
                          ? (isRequestInfo
                              ? AdminColors.amber
                              : AdminColors.blue)
                          : AdminColors.inkPrimary,
                    ),
                  ),
                  if (isRequestInfo)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        'Cần bổ sung',
                        style: GoogleFonts.inter(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: AdminColors.amber,
                        ),
                      ),
                    ),
                  Text(
                    timeStr,
                    style: GoogleFonts.inter(
                      fontSize: 10.5,
                      color: AdminColors.inkMuted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SelectableText(
                message.body,
                style: GoogleFonts.inter(
                  fontSize: 13,
                  color: AdminColors.inkPrimary,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StageBadge extends StatelessWidget {
  final _AdminSupportStage stage;
  final bool isClosed;

  const _StageBadge({required this.stage, required this.isClosed});

  @override
  Widget build(BuildContext context) {
    final label = isClosed ? '${stage.label} · Đã đóng' : stage.label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: stage.backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: stage.color,
        ),
      ),
    );
  }
}

class _CategoryBadge extends StatelessWidget {
  final SupportCategory category;
  final bool compact;

  const _CategoryBadge({required this.category, required this.compact});

  ({String shortLabel, Color color, Color bg}) _visual() {
    switch (category) {
      case SupportCategory.appGuide:
        return (
          shortLabel: 'Hướng dẫn',
          color: AdminColors.blue,
          bg: AdminColors.blueSoftBg,
        );
      case SupportCategory.bugReport:
        return (
          shortLabel: 'Báo lỗi',
          color: AdminColors.crimson,
          bg: AdminColors.crimsonSoftBg,
        );
      case SupportCategory.financialAdvisory:
        return (
          shortLabel: 'Tư vấn TC',
          color: AdminColors.emerald,
          bg: AdminColors.emeraldSoftBg,
        );
      case SupportCategory.other:
        return (
          shortLabel: 'Khác',
          color: AdminColors.inkSecondary,
          bg: AdminColors.controlFill,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _visual();
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: v.bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(category.icon, size: compact ? 11 : 13, color: v.color),
          const SizedBox(width: 4),
          Text(
            compact ? v.shortLabel : category.viLabel,
            style: GoogleFonts.inter(
              fontSize: compact ? 10 : 11,
              fontWeight: FontWeight.w600,
              color: v.color,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptySummaryPill extends StatelessWidget {
  final IconData icon;
  final Color color;
  final Color backgroundColor;
  final String label;

  const _EmptySummaryPill({
    required this.icon,
    required this.color,
    required this.backgroundColor,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.inter(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
