import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/subscription_service.dart';
import '../ui/a4u_theme.dart';
import '../utils/logger.dart';

/// Screen shown when user's subscription has expired or they don't have access to content
class SubscriptionExpiredScreen extends StatefulWidget {
  final String? contentTitle;
  final String? courseId;

  const SubscriptionExpiredScreen({super.key, this.contentTitle, this.courseId});

  @override
  State<SubscriptionExpiredScreen> createState() =>
      _SubscriptionExpiredScreenState();
}

class _SubscriptionExpiredScreenState extends State<SubscriptionExpiredScreen> {
  final SubscriptionService _subscriptionService = SubscriptionService();
  Map<String, dynamic>? _subscriptionStatus;
  bool _isLoading = true;
  bool _isRefreshing = false;

  static const _perks = [
    'Every course and module assigned to you',
    'Videos, PDFs and image resources',
    'Community chat and admin support',
  ];

  @override
  void initState() {
    super.initState();
    _loadSubscriptionStatus();
  }

  Future<void> _loadSubscriptionStatus({bool forceRefresh = false}) async {
    try {
      Logger.i('🔄 Loading subscription status (forceRefresh: $forceRefresh)');
      final status = await _subscriptionService
          .getCurrentUserSubscriptionStatus(forceRefresh: forceRefresh);

      if (mounted) {
        setState(() {
          _subscriptionStatus = status;
          _isLoading = false;
        });
      }
    } catch (error) {
      Logger.e('❌ Error loading subscription status: $error');

      final fallbackStatus = {
        'hasSubscription': false,
        'isActive': false,
        'message':
            'Unable to load subscription status. Please check your connection and try again.',
        'error': true,
      };

      if (mounted) {
        setState(() {
          _subscriptionStatus = fallbackStatus;
          _isLoading = false;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading subscription: ${error.toString()}'),
            backgroundColor: A4UColors.redInk,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            action: SnackBarAction(
              label: 'Retry',
              textColor: Colors.white,
              onPressed: () => _loadSubscriptionStatus(forceRefresh: true),
            ),
          ),
        );
      }
    }
  }

  ({IconData icon, Color bg, Color fg, String title, String message}) _resolveStatus() {
    if (_subscriptionStatus == null) {
      return (
        icon: Icons.info_outline_rounded,
        bg: A4UColors.fill,
        fg: A4UColors.muted,
        title: 'Status unavailable',
        message: 'Unable to load subscription information',
      );
    }

    final hasSubscription =
        _subscriptionStatus!['hasSubscription'] as bool? ?? false;
    final isActive = _subscriptionStatus!['isActive'] as bool? ?? false;
    final message = _subscriptionStatus!['message'] as String?;

    if (!hasSubscription) {
      return (
        icon: Icons.new_releases_outlined,
        bg: A4UColors.blueSoft,
        fg: A4UColors.blueInk,
        title: 'No subscription found',
        message: 'Start your learning journey with an active plan.',
      );
    }

    if (!isActive) {
      final lastEndDate = _subscriptionStatus!['lastEndDate'] as DateTime?;
      String expiredDescription = 'Renew to continue learning';

      if (lastEndDate != null) {
        final daysSinceExpiry = DateTime.now().difference(lastEndDate).inDays;
        expiredDescription =
            'Ended $daysSinceExpiry ${daysSinceExpiry == 1 ? 'day' : 'days'} ago · renew to continue learning';
      }

      return (
        icon: Icons.schedule_rounded,
        bg: A4UColors.amberSoft,
        fg: A4UColors.amberInk,
        title: 'Subscription expired',
        message: expiredDescription,
      );
    }

    return (
      icon: Icons.warning_amber_rounded,
      bg: A4UColors.redSoft,
      fg: A4UColors.redInk,
      title: 'Access restricted',
      message: message ?? 'There seems to be an issue with your subscription access.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final featureName = widget.contentTitle ?? 'Course Library';
    final status = _resolveStatus();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: A4UColors.bg,
        body: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                child: Column(
                  children: [
                    // ── Navy Hero ──
                    A4UNavyHeader(
                      ringTop: -50,
                      ringRight: -70,
                      ringSize: 220,
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 76),
                      child: SizedBox(
                        width: double.infinity,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            A4USquareButton.back(
                              dark: true,
                              onTap: () {
                                if (Navigator.canPop(context)) {
                                  Navigator.maybePop(context);
                                } else {
                                  _handleBackToHome();
                                }
                              },
                            ),
                            const SizedBox(height: 24),
                            const A4UIconTile(
                              icon: Icons.lock_outline_rounded,
                              size: 56,
                              radius: 18,
                              iconSize: 26,
                              background: A4UColors.teal,
                              foreground: A4UColors.tealInk,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Unlock the\n$featureName',
                              style: A4UText.heading(28,
                                  color: Colors.white, height: 1.15),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'An active Aptitude4us subscription gives you access to every course assigned to you.',
                              style: A4UText.body(15,
                                  color: A4UColors.mutedOnDark, height: 1.5),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // ── Cards overlapping the hero ──
                    Transform.translate(
                      offset: const Offset(0, -44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          children: [
                            _isLoading
                                ? Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(20),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      boxShadow: A4UShadows.raised,
                                    ),
                                    child: Row(
                                      children: [
                                        const SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: A4UColors.teal,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Text(
                                          'Checking subscription status…',
                                          style: A4UText.body(14,
                                              color: A4UColors.muted),
                                        ),
                                      ],
                                    ),
                                  )
                                : _StatusCard(
                                    icon: status.icon,
                                    bg: status.bg,
                                    fg: status.fg,
                                    title: status.title,
                                    message: status.message,
                                  ),
                            const SizedBox(height: 16),
                            const _PerksCard(perks: _perks),
                            const SizedBox(height: 14),
                            TextButton(
                              onPressed: _handleContactSupport,
                              child: Text(
                                'Need help? Contact support',
                                style: A4UText.body(13,
                                    color: A4UColors.tealText,
                                    weight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Bottom actions ──
            SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                children: [
                  A4UButton(
                    label: 'Get subscription',
                    trailingIcon: Icons.arrow_forward_rounded,
                    onPressed: _handleRenewSubscription,
                  ),
                  const SizedBox(height: 10),
                  A4UButton(
                    label: _isRefreshing ? 'Checking…' : 'Refresh status',
                    icon: Icons.refresh_rounded,
                    variant: A4UButtonVariant.outline,
                    height: 52,
                    onPressed: _isRefreshing ? null : _handleRefreshStatus,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showA4USuccessToast(
    BuildContext context, {
    String title = 'Subscription activated',
    String message = 'Access granted. Happy learning!',
  }) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.transparent,
          elevation: 0,
          margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          padding: EdgeInsets.zero,
          duration: const Duration(seconds: 3),
          content: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x290B1530),
                  blurRadius: 32,
                  offset: Offset(0, 14),
                ),
              ],
            ),
            child: Row(
              children: [
                const A4UIconTile(
                  icon: Icons.check_rounded,
                  size: 36,
                  radius: 12,
                  iconSize: 19,
                  background: A4UColors.tealSoft,
                  foreground: A4UColors.tealText,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: A4UText.body(14, weight: FontWeight.w600)),
                      Text(message, style: A4UText.body(13, color: A4UColors.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  }

  void _handleRenewSubscription() {
    Logger.i('🔄 User requested subscription renewal');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Subscription', style: A4UText.heading(19)),
        content: Text(
          'Subscription management will be available soon. Please contact support for assistance.',
          style: A4UText.body(14, color: A4UColors.body, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('OK',
                style: A4UText.body(14,
                    color: A4UColors.navy, weight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  Future<void> _handleRefreshStatus() async {
    Logger.i('🔄 Refreshing subscription status');
    if (!mounted) return;
    setState(() {
      _isRefreshing = true;
    });

    try {
      final currentUser = FirebaseAuth.instance.currentUser;
      if (currentUser == null) {
        Logger.w('⚠️ No authenticated user during refresh');
        await _loadSubscriptionStatus(forceRefresh: true);
        if (mounted) setState(() => _isRefreshing = false);
        return;
      }

      final statusFuture = _subscriptionService.getCurrentUserSubscriptionStatus(
        forceRefresh: true,
      );
      final accessFuture = widget.courseId == null
          ? _subscriptionService.checkUserActiveSubscription(
              currentUser.uid,
              forceRefresh: true,
            )
          : _subscriptionService.hasAccessToCourse(
              currentUser.uid,
              widget.courseId!,
              forceRefresh: true,
            );

      final results = await Future.wait([statusFuture, accessFuture]);
      final status = results[0] as Map<String, dynamic>?;
      final hasAccess = results[1] as bool;

      if (!mounted) return;

      setState(() {
        _subscriptionStatus = status;
        _isLoading = false;
        _isRefreshing = false;
      });

      if (hasAccess) {
        Logger.i('✅ Access restored — popping back to content');
        Navigator.of(context).pop({'subscriptionActivated': true});
        _showA4USuccessToast(context);
        return;
      }

      Logger.i('❌ Access still not granted after refresh');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Subscription status updated'),
          backgroundColor: A4UColors.navy,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      );
    } catch (error) {
      Logger.e('❌ Error refreshing subscription access: $error');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isRefreshing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Error checking subscription access'),
            backgroundColor: A4UColors.redInk,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        );
      }
    }
  }

  void _handleBackToHome() {
    Logger.i('🏠 Navigating back to home');
    Navigator.of(context).pushNamedAndRemoveUntil('/', (route) => false);
  }

  void _handleContactSupport() {
    Logger.i('📞 User requested support contact');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Contact support', style: A4UText.heading(19)),
        content: Text(
          'Support contact information:\n\nEmail: support@aptitude4us.com\n\nWe\'ll respond within 24 hours.',
          style: A4UText.body(14, color: A4UColors.body, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('OK',
                style: A4UText.body(14,
                    color: A4UColors.navy, weight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.bg,
    required this.fg,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color bg;
  final Color fg;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: A4UShadows.raised,
      ),
      child: Row(
        children: [
          A4UIconTile(
            icon: icon,
            iconSize: 22,
            background: bg,
            foreground: fg,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: A4UText.body(15, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(message, style: A4UText.body(13, color: A4UColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PerksCard extends StatelessWidget {
  const _PerksCard({required this.perks});
  final List<String> perks;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: A4UColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('INCLUDED WITH YOUR PLAN', style: A4UText.overline()),
          for (final p in perks) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(
                    color: A4UColors.tealSoft,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.check_rounded,
                    size: 15,
                    color: A4UColors.tealText,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(p, style: A4UText.body(15))),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
