import 'dart:async';
import 'package:flutter/material.dart';
import '../../l10n/app_localizations.dart';
import '../../services/auth_service.dart';
import '../../utils/constants.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_card.dart';
import '../../widgets/app_snackbar.dart';
import '../../widgets/app_text_field.dart';

/// Màn hình Quên mật khẩu - Khôi phục bằng liên kết an toàn qua Email (Firebase Auth)
class ForgotPasswordScreen extends StatefulWidget {
  static final RegExp emailValidationRegex = RegExp(
    r'^[^\s@]+@(?:[^\s@.]+\.)+[^\s@.]{2,}$',
  );

  final String? initialEmail;
  final Future<void> Function(String email)? onSendResetEmail;

  const ForgotPasswordScreen({
    super.key,
    this.initialEmail,
    this.onSendResetEmail,
  });

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();

  bool _isSending = false;
  bool _emailSent = false;
  int _cooldownSeconds = 0;
  Timer? _cooldownTimer;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialEmail?.trim();
    if (initial != null && initial.isNotEmpty) {
      _emailController.text = initial;
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _emailController.dispose();
    super.dispose();
  }

  void _startCooldown([int seconds = 60]) {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = seconds);
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        setState(() => _cooldownSeconds = 0);
        timer.cancel();
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _handleSendResetLink() async {
    if (_isSending || _cooldownSeconds > 0) return;
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final email = _emailController.text.trim();
    setState(() => _isSending = true);

    try {
      if (widget.onSendResetEmail != null) {
        await widget.onSendResetEmail!(email);
      } else {
        await AuthService().sendPasswordResetEmail(email);
      }
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _emailSent = true;
      });
      _startCooldown();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSending = false);
      final cleanError = e.toString().replaceFirst('Exception: ', '');
      AppSnackbar.show(context, cleanError, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDarkMode;
    final accent = context.appAccent;
    final successColor = context.appIncome;
    final subtitleColor =
        isDark ? const Color(0xFFCBD5E1) : context.appTextSecondary;
    final tipBgColor =
        isDark ? const Color(0xFF111C33) : AppColors.infoBackground;
    final tipBorderColor = isDark
        ? accent.withValues(alpha: 0.28)
        : AppColors.primary.withValues(alpha: 0.18);
    final tipTextColor =
        isDark ? const Color(0xFFE2E8F0) : AppColors.slate600;

    return Scaffold(
      backgroundColor: context.appBackground,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: context.tr('common_back'),
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            color: context.appTextPrimary,
            size: 20,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          context.tr('forgot_pw_title'),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: context.appTextPrimary,
          ),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth >= 600 ? 32.0 : 20.0;
            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: 20,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (constraints.maxHeight - 40).clamp(0.0, double.infinity),
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Form(
                      key: _formKey,
                      child: AutofillGroup(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Biểu tượng trung tâm dùng token tương phản cao theo Dark/Light Mode
                            Center(
                              child: ExcludeSemantics(
                                child: Container(
                                  key: const ValueKey('forgot_pw_hero_badge'),
                                  width: 76,
                                  height: 76,
                                  decoration: BoxDecoration(
                                    color: accent.withValues(
                                      alpha: isDark ? 0.14 : 0.10,
                                    ),
                                    borderRadius: BorderRadius.circular(22),
                                    border: Border.all(
                                      color: accent.withValues(
                                        alpha: isDark ? 0.36 : 0.20,
                                      ),
                                      width: 1.2,
                                    ),
                                    boxShadow: isDark
                                        ? [
                                            BoxShadow(
                                              color: accent.withValues(
                                                alpha: 0.18,
                                              ),
                                              blurRadius: 24,
                                              spreadRadius: -2,
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Icon(
                                    Icons.mark_email_read_outlined,
                                    size: 38,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 24),
                            Text(
                              context.tr('forgot_pw_heading'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.3,
                                color: context.appTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              context.tr('forgot_pw_subtitle'),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 14,
                                color: subtitleColor,
                                height: 1.55,
                              ),
                            ),
                            const SizedBox(height: 28),
                            if (_emailSent) ...[
                              Semantics(
                                liveRegion: true,
                                child: Container(
                                  key: const ValueKey('forgot_pw_sent_banner'),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: successColor.withValues(
                                      alpha: isDark ? 0.14 : 0.09,
                                    ),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: successColor.withValues(
                                        alpha: isDark ? 0.45 : 0.35,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      ExcludeSemantics(
                                        child: Icon(
                                          Icons.check_circle_outline_rounded,
                                          color: successColor,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          context.tr(
                                            'forgot_pw_sent_banner',
                                            params: {
                                              'email':
                                                  _emailController.text.trim(),
                                            },
                                          ),
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w500,
                                            color: context.appTextPrimary,
                                            height: 1.45,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                            AppCard(
                              padding: const EdgeInsets.all(20),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  AppTextField(
                                    controller: _emailController,
                                    labelText:
                                        context.tr('forgot_pw_email_label'),
                                    hintText: 'example@gmail.com',
                                    prefixIcon: Icons.email_outlined,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.done,
                                    autofillHints: const [AutofillHints.email],
                                    onFieldSubmitted: (_) =>
                                        _handleSendResetLink(),
                                    validator: (v) {
                                      if (v == null || v.trim().isEmpty) {
                                        return context
                                            .tr('forgot_pw_email_required');
                                      }
                                      if (!ForgotPasswordScreen
                                          .emailValidationRegex
                                          .hasMatch(v.trim())) {
                                        return context
                                            .tr('forgot_pw_email_invalid');
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 20),
                                  AppButton(
                                    text: _cooldownSeconds > 0
                                        ? context.tr(
                                            'forgot_pw_resend_cooldown',
                                            params: {
                                              'seconds':
                                                  _cooldownSeconds.toString(),
                                            },
                                          )
                                        : (_emailSent
                                            ? context
                                                .tr('forgot_pw_resend_btn')
                                            : context.tr('forgot_pw_send_btn')),
                                    icon: Icons.send_rounded,
                                    isLoading: _isSending,
                                    onPressed: _cooldownSeconds > 0
                                        ? null
                                        : _handleSendResetLink,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            Container(
                              key: const ValueKey('forgot_pw_spam_tip_box'),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: tipBgColor,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: tipBorderColor),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  ExcludeSemantics(
                                    child: Padding(
                                      padding: const EdgeInsets.only(top: 1),
                                      child: Icon(
                                        Icons.info_outline_rounded,
                                        size: 19,
                                        color: accent,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      context.tr('forgot_pw_spam_tip'),
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: tipTextColor,
                                        height: 1.5,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 24),
                            Center(
                              child: TextButton.icon(
                                key: const ValueKey('forgot_pw_back_login_btn'),
                                onPressed: () => Navigator.of(context).pop(),
                                style: TextButton.styleFrom(
                                  foregroundColor: accent,
                                  minimumSize: const Size(48, 48),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(
                                      AppColors.radiusControl,
                                    ),
                                  ),
                                  overlayColor: accent.withValues(alpha: 0.12),
                                ),
                                icon: Icon(
                                  Icons.arrow_back_rounded,
                                  size: 18,
                                  color: accent,
                                ),
                                label: Text(
                                  context.tr('forgot_pw_back_login'),
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                    color: accent,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
