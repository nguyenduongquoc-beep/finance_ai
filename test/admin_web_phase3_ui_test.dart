import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finance_ai_app/admin_web/screens/admin_login_screen.dart';
import 'package:finance_ai_app/admin_web/screens/admin_web_shell_screen.dart';
import 'package:finance_ai_app/admin_web/services/admin_web_service.dart';
import 'package:finance_ai_app/models/admin_audit_log_model.dart';
import 'package:finance_ai_app/models/monthly_financial_plan.dart';
import 'package:finance_ai_app/models/user_model.dart';
import 'package:finance_ai_app/services/firestore_service.dart';
import 'package:finance_ai_app/utils/constants.dart';

void main() {
  late FakeFirebaseFirestore fakeFirestore;
  late FirestoreService firestoreService;
  late List<Map<String, dynamic>> cloudCalls;
  late AdminWebService adminService;

  setUp(() async {
    fakeFirestore = FakeFirebaseFirestore();
    firestoreService = FirestoreService(firestore: fakeFirestore);
    cloudCalls = [];

    await fakeFirestore.collection('users').doc('admin_01').set(
          AppUser(
            uid: 'admin_01',
            name: 'Quản trị viên Hệ thống',
            email: 'admin@financeai.vn',
            role: 'admin',
            status: 'active',
            createdAt: DateTime(2026, 9, 1),
          ).toMap(),
        );
    await fakeFirestore.collection('users').doc('user_01').set(
          AppUser(
            uid: 'user_01',
            name: 'Nguyễn Văn An',
            email: 'an@gmail.com',
            role: 'user',
            status: 'active',
            createdAt: DateTime(2026, 10, 5),
          ).toMap(),
        );

    await fakeFirestore.collection('system_categories').doc('sys_1').set(
          const SystemCategoryTemplate(
            id: 'sys_1',
            name: 'Ăn uống',
            type: 'expense',
            icon: 'restaurant',
            color: 0xFFEF4444,
            isEssential: false,
            isActive: true,
          ).toMap(),
        );

    // Seed 1 bản ghi nhật ký cũ (legacy AI config) để xác nhận tab Nhật ký hiển thị an toàn
    await fakeFirestore.collection('admin_logs').doc('legacy_ai_log_1').set(
          AdminAuditLog(
            id: 'legacy_ai_log_1',
            adminId: 'admin_01',
            adminEmail: 'admin@financeai.vn',
            action: 'PUBLISH_CONFIG',
            targetType: 'config',
            targetId: 'ai_runtime',
            targetLabel: 'ai_runtime v1',
            details: 'Bản ghi lịch sử cũ trước khi tinh gọn phân hệ AI',
            source: 'cloud_function',
            createdAt: DateTime(2026, 11, 1, 8, 30),
          ).toMap(),
        );

    adminService = AdminWebService(
      firestoreService: firestoreService,
      cloudCaller: (functionName, payload) async {
        cloudCalls.add({'functionName': functionName, 'payload': payload});
        switch (functionName) {
          case 'adminVerifySession':
            return {
              'success': true,
              'uid': 'admin_01',
              'email': 'admin@financeai.vn',
              'name': 'Quản trị viên Hệ thống',
              'role': 'admin',
              'status': 'active',
              'hasAdminClaim': true,
              'hasFirestoreRole': true,
              'claimsSynced': false,
            };
          case 'adminListUsers':
            final snap = await fakeFirestore.collection('users').get();
            final users = snap.docs.map((doc) {
              final d = doc.data();
              return {
                'uid': doc.id,
                'name': d['name'] ?? '',
                'email': d['email'] ?? '',
                'role': d['role'] ?? 'user',
                'status': d['status'] ?? 'active',
                'occupation': d['occupation'],
                'createdAt': d['createdAt'],
              };
            }).toList();
            return {'success': true, 'users': users};
          case 'adminSetUserRole':
            await fakeFirestore
                .collection('users')
                .doc(payload['targetUid'].toString())
                .set({'role': payload['role']}, SetOptions(merge: true));
            return {'success': true, 'role': payload['role']};
          default:
            return {'success': true};
        }
      },
    );
  });

  void setDesktopViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
  }

  group('Admin Web UI — 6-Tab Core Platform Ops Shell & Dashboard', () {
    testWidgets(
      '1. Shell hiển thị đúng 6 khu vực quản trị cốt lõi, không còn 4 phân hệ AI, giữ Guard, hiển thị an toàn log cũ & hỗ trợ Responsive hẹp',
      (tester) async {
        setDesktopViewport(tester);

        await tester.pumpWidget(
          MaterialApp(
            home: AdminWebShellScreen(
              adminService: adminService,
              adminUidOverride: 'admin_01',
              tokenClaimsOverride: const {'admin': true},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Dashboard Tổng quan'), findsAtLeastNWidgets(1));
        expect(find.text('Quản lý Người dùng'), findsOneWidget);
        expect(find.text('Danh mục Hệ thống'), findsOneWidget);
        expect(find.text('Thông báo Hệ thống'), findsOneWidget);
        expect(find.text('Nhật ký Quản trị'), findsOneWidget);
        expect(find.text('Tư vấn & Hỗ trợ'), findsOneWidget);

        // Xác nhận hoàn toàn không còn các mục điều hướng AI Governance đã gỡ bỏ
        expect(find.text('AI Studio & Sandbox'), findsNothing);
        expect(find.text('Platform Ops'), findsNothing);
        expect(find.byKey(const ValueKey('kpi_ai_runtime')), findsNothing);

        // Kiểm tra 4 thẻ KPI Dashboard cốt lõi
        expect(find.byKey(const ValueKey('kpi_total_users')), findsOneWidget);
        expect(find.byKey(const ValueKey('kpi_active_users')), findsOneWidget);
        expect(find.byKey(const ValueKey('kpi_locked_users')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('kpi_system_categories')),
          findsOneWidget,
        );

        // Điều hướng qua tab Quản lý Người dùng (index 1) -> thuần Spark, gỡ nút Đổi vai trò & Xóa, chỉ còn Chi tiết + Khóa/Mở khóa
        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_1')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('admin_users_refresh_btn')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('toggle_role_user_01')), findsNothing);
        expect(find.byKey(const ValueKey('delete_user_user_01')), findsNothing);
        expect(find.byKey(const ValueKey('toggle_lock_admin_01')), findsNothing);
        expect(
          find.byKey(const ValueKey('toggle_lock_user_01')),
          findsOneWidget,
        );

        // Khóa user_01 bằng hộp thoại nhóm lý do chuẩn hóa (ghi WriteBatch vào users + admin_logs)
        await tester.tap(find.byKey(const ValueKey('toggle_lock_user_01')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('lock_reason_preset_suspicious_access')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('admin_confirm_lock_btn')));
        await tester.pumpAndSettle();

        final updatedUser = await firestoreService.getUserProfile('user_01');
        expect(updatedUser?.isLocked, isTrue);
        expect(updatedUser?.lockReason, contains('Nghi vấn truy cập bất thường'));
        expect(updatedUser?.lockedAt, isNotNull);
        expect(updatedUser?.lockedBy, 'admin@financeai.vn');

        // Điều hướng sang Danh mục (2), Thông báo (3), Nhật ký (4)
        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_2')));
        await tester.pumpAndSettle();
        expect(find.text('Ăn uống'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_3')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_4')));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Nhật ký Quản trị Bất biến'),
          findsOneWidget,
        );
        expect(find.text('Tài khoản User'), findsOneWidget);
        expect(find.text('Danh mục hệ thống'), findsOneWidget);
        expect(find.text('Thông báo hệ thống'), findsOneWidget);
        expect(find.text('Cấu hình AI'), findsNothing);
        // Log lịch sử cũ trong DB vẫn hiển thị an toàn
        expect(find.text('Xuất bản cấu hình AI / Tri thức'), findsOneWidget);

        // Kiểm tra responsive hẹp (< 860px) không crash
        tester.view.physicalSize = const Size(700, 900);
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
      },
    );

    testWidgets(
      '2. Biểu đồ tăng trưởng hỗ trợ chọn năm, 6 tháng đầu/cuối, chạm chọn tháng và Tooltip tương phản cao (không trùng màu nền)',
      (tester) async {
        setDesktopViewport(tester);

        await fakeFirestore.collection('users').doc('user_2025_h1').set(
              AppUser(
                uid: 'user_2025_h1',
                name: 'Lê Năm Cũ',
                email: 'legacy2025@gmail.com',
                role: 'user',
                status: 'active',
                createdAt: DateTime(2025, 3, 15),
              ).toMap(),
            );
        await fakeFirestore.collection('users').doc('user_2026_h1').set(
              AppUser(
                uid: 'user_2026_h1',
                name: 'Trần Đầu Năm',
                email: 'early2026@gmail.com',
                role: 'user',
                status: 'active',
                createdAt: DateTime(2026, 2, 10),
              ).toMap(),
            );

        await tester.pumpWidget(
          MaterialApp(
            home: AdminWebShellScreen(
              adminService: adminService,
              adminUidOverride: 'admin_01',
              tokenClaimsOverride: const {'admin': true},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Có bộ chọn năm & nút chuyển 6 tháng đầu / 6 tháng cuối giống User Dashboard
        expect(
          find.byKey(const ValueKey('admin_growth_year_dropdown')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('admin_growth_half_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('admin_growth_half_2')),
          findsOneWidget,
        );
        expect(find.text('6 tháng đầu (T1–T6)'), findsOneWidget);
        expect(find.text('6 tháng cuối (T7–T12)'), findsOneWidget);

        // 2. Chuyển sang 6 tháng cuối (T7–T12) -> hiển thị 07..12 và chạm tháng 09 của năm hiện tại
        await tester.tap(find.byKey(const ValueKey('admin_growth_half_2')));
        await tester.pumpAndSettle();

        final currentYear = DateTime.now().year;
        final month09Label = '09/$currentYear';
        expect(find.text(month09Label), findsOneWidget);
        expect(find.text('01/$currentYear'), findsNothing);

        await tester.tap(find.text(month09Label));
        await tester.pumpAndSettle();
        expect(find.text('Tháng $month09Label'), findsOneWidget);

        // 3. Kiểm tra Tooltip của BarChart có nền tối (AppColors.slate900) & chữ trắng tương phản rõ
        final barChart = tester.widget<BarChart>(find.byType(BarChart));
        final tooltipData = barChart.data.barTouchData.touchTooltipData;
        final dummyGroup = barChart.data.barGroups[2];
        final tooltipBg = tooltipData.getTooltipColor(dummyGroup);
        expect(tooltipBg, AppColors.slate900);

        final tooltipItem = tooltipData.getTooltipItem(
          dummyGroup,
          2,
          dummyGroup.barRods.first,
          0,
        );
        expect(tooltipItem, isNotNull);
        expect(tooltipItem!.text, contains(month09Label));
        expect(tooltipItem.children, isNotNull);
        expect(tooltipItem.children!.first.style?.color, Colors.white);

        // 4. Chuyển sang 6 tháng đầu (T1–T6) -> hiển thị 01..06
        await tester.tap(find.byKey(const ValueKey('admin_growth_half_1')));
        await tester.pumpAndSettle();
        expect(find.text('02/$currentYear'), findsOneWidget);
        expect(find.text(month09Label), findsNothing);

        // 5. Đổi năm sang 2025 trên Dropdown -> cập nhật nhãn trục X & số liệu thực tế năm 2025
        await tester.tap(find.byType(DropdownButton<int>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('2025').last);
        await tester.pumpAndSettle();

        expect(find.text('03/2025'), findsOneWidget);
        await tester.tap(find.text('03/2025'));
        await tester.pumpAndSettle();
        expect(find.text('Tháng 03/2025'), findsOneWidget);
        expect(find.text('1 tài khoản'), findsAtLeastNWidgets(1));

        // 6. Kiểm tra service computeMonthlyGrowthForHalf trực tiếp
        final users = await adminService.listUsersViaBackend(adminUid: 'admin_01');
        final h1Buckets = adminService.computeMonthlyGrowthForHalf(
          users: users,
          year: 2026,
          half: 1,
        );
        expect(h1Buckets.map((b) => b.monthKey).toList(), [
          '01/2026',
          '02/2026',
          '03/2026',
          '04/2026',
          '05/2026',
          '06/2026',
        ]);
        expect(h1Buckets[1].newUsersCount, 1); // user_2026_h1 (02/2026)
        expect(h1Buckets[1].cumulativeUsersCount, 2); // + user_2025_h1
      },
    );

    testWidgets(
      '3. Bố cục Blue & White Dashboard & Sidebar 3 khu vực: cuộn giữa độc lập, Bảo mật thu gọn bấm xem chi tiết, Menu tài khoản gọn & an toàn ở màn hình thấp',
      (tester) async {
        setDesktopViewport(tester);

        await tester.pumpWidget(
          MaterialApp(
            home: AdminWebShellScreen(
              adminService: adminService,
              adminUidOverride: 'admin_01',
              tokenClaimsOverride: const {'admin': true},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // TopBar hiển thị tên trang + mô tả & nút đăng xuất ở TopBar
        expect(
          find.text('Tổng quan hoạt động và thống kê hệ thống'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('admin_shell_logout_btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('admin_topbar_sidebar_toggle')),
          findsOneWidget,
        );

        // Kiểm tra 3 khu vực rõ ràng trên Sidebar: Logo trên, danh sách cuộn giữa, Bảo mật thu gọn & Tài khoản ở dưới
        expect(
          find.byKey(const ValueKey('admin_sidebar_logo_toggle')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('admin_sidebar_nav_scroll')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('admin_sidebar_privacy_card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('admin_sidebar_account_menu')),
          findsOneWidget,
        );

        // Nhấn thẻ Bảo mật Dữ liệu Riêng tư thu gọn -> mở dialog đầy đủ nội dung
        await tester.tap(
          find.byKey(const ValueKey('admin_sidebar_privacy_card')),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('tuân thủ tuyệt đối nguyên tắc Zero-Knowledge'),
          findsOneWidget,
        );
        await tester.tap(find.text('Đã hiểu'));
        await tester.pumpAndSettle();

        // Nhấn khu vực tài khoản ở cuối Sidebar -> mở menu có thông tin Admin, Bảo mật & Đăng xuất
        await tester.tap(
          find.byKey(const ValueKey('admin_sidebar_account_menu')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('admin_sidebar_menu_privacy')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('admin_sidebar_logout_btn')),
          findsOneWidget,
        );
        // Đóng PopupMenu trước khi thao tác tiếp
        await tester.tapAt(const Offset(600, 120));
        await tester.pumpAndSettle();

        // Thu gọn / mở rộng Sidebar qua nút trên TopBar
        final sidebarFinder =
            find.byKey(const ValueKey('admin_sidebar_container'));
        expect(tester.getSize(sidebarFinder).width, 264.0);
        await tester.tap(
          find.byKey(const ValueKey('admin_topbar_sidebar_toggle')),
        );
        await tester.pumpAndSettle();
        expect(tester.getSize(sidebarFinder).width, 76.0);
        expect(
          find.byKey(const ValueKey('admin_sidebar_account_menu')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('admin_topbar_sidebar_toggle')),
        );
        await tester.pumpAndSettle();
        expect(tester.getSize(sidebarFinder).width, 264.0);

        // Hai khu vực Tài khoản đăng ký gần đây & Nhật ký quản trị gần đây nằm cạnh nhau cân đối
        final recentUsersCard =
            find.byKey(const ValueKey('admin_recent_users_card'));
        final recentLogsCard =
            find.byKey(const ValueKey('admin_recent_logs_card'));
        expect(recentUsersCard, findsOneWidget);
        expect(recentLogsCard, findsOneWidget);
        final usersSize = tester.getSize(recentUsersCard);
        final logsSize = tester.getSize(recentLogsCard);
        expect((usersSize.width - logsSize.width).abs(), lessThan(2.0));
        expect(
          tester.getTopLeft(recentLogsCard).dx,
          greaterThan(tester.getTopLeft(recentUsersCard).dx),
        );

        // Liên kết "Xem tất cả" -> tab Quản lý Người dùng (1)
        final viewAllUsersFinder = find.text('Xem tất cả');
        await tester.ensureVisible(viewAllUsersFinder);
        await tester.tap(viewAllUsersFinder);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('admin_users_refresh_btn')),
          findsOneWidget,
        );

        // Quay lại Dashboard (0) -> bấm "Xem toàn bộ log" -> tab Nhật ký Quản trị (4)
        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_0')));
        await tester.pumpAndSettle();
        final viewAllLogsFinder = find.text('Xem toàn bộ log');
        await tester.ensureVisible(viewAllLogsFinder);
        await tester.tap(viewAllLogsFinder);
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Nhật ký Quản trị Bất biến'),
          findsOneWidget,
        );

        // Kiểm tra chiều cao thấp (1024x445 và 1024x360):
        // Thẻ Bảo mật tự thu gọn khỏi chân Sidebar để nhường chỗ danh sách chức năng;
        // khu vực giữa cuộn độc lập để truy cập trọn vẹn tới mục cuối cùng mà không bị che khuất.
        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_0')));
        tester.view.physicalSize = const Size(1024, 445);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('kpi_total_users')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('admin_sidebar_privacy_card')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('admin_sidebar_account_menu')),
          findsOneWidget,
        );

        // Ép chiều cao cực thấp 360px -> cuộn vùng giữa tới mục cuối cùng (Tư vấn & Hỗ trợ)
        tester.view.physicalSize = const Size(1024, 360);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final lastTabFinder = find.byKey(const ValueKey('admin_nav_tab_5'));
        await tester.scrollUntilVisible(
          lastTabFinder,
          100,
          scrollable: find.descendant(
            of: find.byKey(const ValueKey('admin_sidebar_nav_scroll')),
            matching: find.byType(Scrollable),
          ),
        );
        await tester.pumpAndSettle();
        expect(lastTabFinder, findsOneWidget);
        await tester.tap(lastTabFinder);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          find.text('Tiếp nhận và phản hồi yêu cầu hỗ trợ người dùng'),
          findsOneWidget,
        );

        // Kiểm tra Sidebar ở chế độ thu gọn trên màn hình thấp vẫn không lỗi
        await tester.tap(
          find.byKey(const ValueKey('admin_topbar_sidebar_toggle')),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getSize(sidebarFinder).width, 76.0);
      },
    );

    testWidgets(
      '4. Giao diện Blue & White mới trên 4 phân hệ Users, Categories, Announcements, Audit Logs: KPI strip, bộ lọc nâng cao, xem chi tiết log & không tràn trên màn hình thấp',
      (tester) async {
        setDesktopViewport(tester);

        await fakeFirestore.collection('users').doc('user_google_02').set(
              AppUser(
                uid: 'user_google_02',
                name: 'Phạm Google',
                email: 'googleuser@gmail.com',
                role: 'user',
                status: 'active',
                authProvider: 'google',
                createdAt: DateTime(2026, 11, 10),
              ).toMap(),
            );
        await fakeFirestore.collection('system_categories').doc('sys_income_1').set(
              const SystemCategoryTemplate(
                id: 'sys_income_1',
                name: 'Lương Tháng',
                type: 'income',
                icon: 'work',
                color: 0xFF10B981,
                isEssential: false,
                isActive: true,
              ).toMap(),
            );
        await fakeFirestore.collection('system_announcements').doc('ann_active_1').set(
              SystemAnnouncement(
                id: 'ann_active_1',
                title: 'Cập nhật Smart OCR',
                content: 'Hệ thống đã cải thiện độ chính xác quét hóa đơn.',
                isActive: true,
                createdAt: DateTime(2026, 11, 12, 9, 0),
              ).toMap(),
            );
        await fakeFirestore.collection('system_announcements').doc('ann_paused_1').set(
              SystemAnnouncement(
                id: 'ann_paused_1',
                title: 'Bảo trì dự phòng',
                content: 'Thông báo đã tạm ẩn.',
                isActive: false,
                createdAt: DateTime(2026, 11, 11, 8, 0),
              ).toMap(),
            );

        await tester.pumpWidget(
          MaterialApp(
            home: AdminWebShellScreen(
              adminService: adminService,
              adminUidOverride: 'admin_01',
              tokenClaimsOverride: const {'admin': true},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Tab Quản lý Người dùng: KPI + lọc nguồn đăng nhập + đặt lại + responsive 1024x445 & 760x445
        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_1')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('users_kpi_total')), findsOneWidget);
        expect(find.byKey(const ValueKey('users_kpi_active')), findsOneWidget);
        expect(find.byKey(const ValueKey('users_kpi_locked')), findsOneWidget);
        expect(find.byKey(const ValueKey('users_kpi_admins')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('admin_users_provider_google')));
        await tester.pumpAndSettle();
        expect(find.text('Phạm Google'), findsOneWidget);
        expect(find.text('Nguyễn Văn An'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('admin_users_reset_filters_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Nguyễn Văn An'), findsOneWidget);

        tester.view.physicalSize = const Size(1024, 445);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        tester.view.physicalSize = const Size(760, 445);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        setDesktopViewport(tester);
        await tester.pumpAndSettle();

        // 2. Tab Danh mục Hệ thống: KPI + lọc Thiết yếu/Linh hoạt + tìm kiếm + live preview
        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_2')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('cat_kpi_total')), findsOneWidget);
        expect(find.byKey(const ValueKey('cat_kpi_expense')), findsOneWidget);
        expect(find.byKey(const ValueKey('cat_kpi_income')), findsOneWidget);
        expect(find.byKey(const ValueKey('cat_kpi_active')), findsOneWidget);
        await tester.enterText(
          find.byKey(const ValueKey('admin_cat_search_input')),
          'Lương',
        );
        await tester.pumpAndSettle();
        expect(find.text('Lương Tháng'), findsOneWidget);
        expect(find.text('Ăn uống'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('admin_cat_reset_filters_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Ăn uống'), findsOneWidget);

        tester.view.physicalSize = const Size(1024, 445);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        setDesktopViewport(tester);
        await tester.pumpAndSettle();

        // 3. Tab Thông báo Hệ thống: KPI + lọc trạng thái + tìm kiếm
        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_3')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('ann_kpi_total')), findsOneWidget);
        expect(find.byKey(const ValueKey('ann_kpi_active')), findsOneWidget);
        expect(find.byKey(const ValueKey('ann_kpi_paused')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('admin_ann_status_paused')));
        await tester.pumpAndSettle();
        expect(find.text('Bảo trì dự phòng'), findsOneWidget);
        expect(find.text('Cập nhật Smart OCR'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('admin_ann_reset_filters_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Cập nhật Smart OCR'), findsOneWidget);

        tester.view.physicalSize = const Size(1024, 445);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        setDesktopViewport(tester);
        await tester.pumpAndSettle();

        // 4. Tab Nhật ký Quản trị: KPI + lọc kết quả + mở dialog Read-Only xem chi tiết log
        await tester.tap(find.byKey(const ValueKey('admin_nav_tab_4')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('audit_kpi_total')), findsOneWidget);
        expect(find.byKey(const ValueKey('audit_kpi_success')), findsOneWidget);
        expect(find.byKey(const ValueKey('audit_kpi_failed')), findsOneWidget);
        expect(find.byKey(const ValueKey('audit_kpi_today')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('inspect_log_legacy_ai_log_1')));
        await tester.pumpAndSettle();
        expect(
          find.text('Bản ghi bất biến (Không thể chỉnh sửa/xóa)'),
          findsOneWidget,
        );
        await tester.tap(find.text('Đóng'));
        await tester.pumpAndSettle();

        tester.view.physicalSize = const Size(1024, 445);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '5. AdminLoginScreen phong cách Blue & White: Split-Panel trên Desktop, Card gọn trên màn hình thấp/hẹp, validation rõ ràng & đăng nhập Admin thành công',
      (tester) async {
        setDesktopViewport(tester);

        await tester.pumpWidget(
          MaterialApp(
            home: AdminLoginScreen(
              adminService: adminService,
              customSignInUidProvider: (_, __) async => 'admin_01',
              tokenClaimsOverride: const {'admin': true},
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Desktop 1440x1080 -> hiển thị Split-Panel với cột thương hiệu & bảo mật bên trái
        expect(
          find.byKey(const ValueKey('admin_login_split_card')),
          findsOneWidget,
        );
        expect(find.text('Kiểm soát quyền 3 lớp'), findsOneWidget);
        expect(find.text('Nguyên tắc Zero-Knowledge'), findsOneWidget);
        expect(find.text('Nhật ký Quản trị Bất biến'), findsOneWidget);

        // Laptop Windows scale 125% (1092x614) & biên hẹp nhất của Split-Panel (900x560) -> không tràn IntrinsicHeight
        tester.view.physicalSize = const Size(1092, 614);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('admin_login_split_card')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        tester.view.physicalSize = const Size(900, 560);
        tester.platformDispatcher.textScaleFactorTestValue = 1.25;
        addTearDown(() => tester.platformDispatcher.clearTextScaleFactorTestValue());
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('admin_login_split_card')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        tester.platformDispatcher.clearTextScaleFactorTestValue();

        // Chuyển sang màn hình laptop thấp (1024x445) & hẹp (760x445) -> tự chuyển sang Card đơn, không tràn layout
        tester.view.physicalSize = const Size(1024, 445);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('admin_login_compact_card')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        tester.view.physicalSize = const Size(760, 445);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        setDesktopViewport(tester);
        await tester.pumpAndSettle();

        // Submit form rỗng -> hiện lỗi inline validation
        await tester.tap(find.byKey(const ValueKey('admin_login_submit_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Vui lòng nhập email hợp lệ'), findsOneWidget);
        expect(find.text('Mật khẩu tối thiểu 6 ký tự'), findsOneWidget);

        // Nhập đúng thông tin Admin & đăng nhập -> vào thẳng AdminWebShellScreen
        await tester.enterText(
          find.byKey(const ValueKey('admin_login_email')),
          'admin@financeai.vn',
        );
        await tester.enterText(
          find.byKey(const ValueKey('admin_login_password')),
          'Admin@123',
        );
        await tester.tap(find.byKey(const ValueKey('admin_login_submit_btn')));
        await tester.pumpAndSettle();

        expect(find.byType(AdminWebShellScreen), findsOneWidget);
        expect(find.byKey(const ValueKey('kpi_total_users')), findsOneWidget);
      },
    );
  });
}
