import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../services/auth_service.dart';
import '../services/auth_persistence_service.dart';
// [DISABLED] Student progress tracking removed from the product.
// import '../providers/progress_provider.dart';
import '../utils/app_colors.dart';
import '../utils/logger.dart';
import '../models/user_model.dart';
import '../utils/adaptive_navigation.dart';
import 'login_screen.dart';
import '../utils/tab_notifier.dart';
import '../providers/session_provider.dart';
import 'chat_screen.dart';
import 'community_chat_screen.dart';
// import 'past_questions_screen.dart'; // Past Questions chat disabled
import 'dart:async';
import 'terms_conditions_screen.dart';
import '../ui/a4u_theme.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Future<UserModel?>? _userDataFuture;
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    // Cache the future to prevent re-firing on rebuild
    _userDataFuture = Provider.of<AuthService>(context, listen: false).getUserData();
    _loadAppVersion();
  }

  Future<void> _loadAppVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _appVersion = 'v${info.version}';
        });
      }
    } catch (e) {
      Logger.e('Could not load app version: $e');
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _logout() async {
    if (!mounted) return;

    bool dialogShown = false;

    try {
      // Show loading indicator
      if (!mounted) return;

      dialogShown = true;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (BuildContext dialogContext) {
          return const Center(
            child: CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(AppColors.secondary),
            ),
          );
        },
      );

      if (!mounted) return;

      final authService = Provider.of<AuthService>(context, listen: false);

      // Try normal logout with a timeout
      bool logoutCompleted = false;

      // Create a completer to track emergency logout
      final emergencyCompleter = Completer<void>();

      // Start a timer for timeout
      Future.delayed(const Duration(seconds: 5), () async {
        if (!logoutCompleted) {
          Logger.w("Logout timeout, using emergency logout");
          try {
            await authService.emergencySignOut();
            logoutCompleted = true;
            if (!emergencyCompleter.isCompleted) {
              emergencyCompleter.complete();
            }
          } catch (e) {
            Logger.e("Error in emergency logout: $e");
            if (!emergencyCompleter.isCompleted) {
              emergencyCompleter.completeError(e);
            }
          }
        }
      });

      // Try normal logout
      try {
        await authService.signOut();
        logoutCompleted = true;
      } catch (e) {
        // Wait for emergency logout to complete if it's running
        if (!logoutCompleted && !emergencyCompleter.isCompleted) {
          await emergencyCompleter.future;
        } else if (!logoutCompleted) {
          // If emergency logout hasn't started yet, do it now
          await authService.emergencySignOut();
          logoutCompleted = true;
        }
      }

      // Close the dialog if it was shown
      if (dialogShown && mounted) {
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      }

      // Reset tab notifier so the next login starts on Home tab
      activeTabNotifier.value = 0;

      // Clear session provider state (subscription cache, observers, epoch)
      if (mounted) {
        try {
          Provider.of<SessionProvider>(context, listen: false).clear();
        } catch (e) {
          Logger.e('Error clearing session provider (non-fatal): $e');
        }
      }

      // Navigate to login screen
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginScreen()),
              (route) => false,
            );
          }
        });
      }
    } catch (e) {
      Logger.e('Error during logout: $e');

      // Close the loading dialog if it was open
      if (dialogShown && mounted) {
        if (Navigator.canPop(context)) {
          Navigator.pop(context);
        }
      }

      // Show error message if still mounted
      if (mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Could not sign out. Please restart the app.'),
                backgroundColor: Colors.red,
              ),
            );
          }
        });
      }
    }
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          title: const Text('Logout'),
          content: const Text('Are you sure you want to logout?'),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(
                'Cancel',
                style: TextStyle(color: Colors.grey[600]),
              ),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context); // Close dialog
                _logout(); // Perform logout
              },
              child: const Text(
                'Logout',
                style: TextStyle(color: AppColors.error),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final currentUserId = authService.currentUser?.uid;
    // [DISABLED] Student progress tracking removed from the product.
    // // Read progress from centralized provider — select only the fields
    // // this screen needs to avoid rebuilds from unrelated progress changes.
    // final examReadiness = context.select<ProgressProvider, double>(
      // (p) => p.examReadiness,
    // );
    // final currentStreak = context.select<ProgressProvider, int>(
      // (p) => p.currentStreak,
    // );
    // final totalCoursesCompleted = context.select<ProgressProvider, int>(
      // (p) => p.totalCoursesCompleted,
    // );

    if (currentUserId == null) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text('Please log in to view your profile'),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () async {
                  await AuthPersistenceService.clearAll();
                  if (!mounted) return;
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(
                      builder: (context) => const LoginScreen(),
                    ),
                    (route) => false,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 32,
                    vertical: 16,
                  ),
                ),
                child: const Text('Go to Login'),
              ),
            ],
          ),
        ),
      );
    }

    return FutureBuilder<UserModel?>(
      future: _userDataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            backgroundColor: A4UColors.bg,
            body: Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.secondary),
              ),
            ),
          );
        }

        final userData = snapshot.data;
        final coursesEnrolled = userData?.assignedCourseIds.length ?? 0;
        final subscriptionActive = context.select<SessionProvider, bool>(
          (s) => s.hasActiveSubscription,
        );
        final versionText = _appVersion.isNotEmpty
            ? 'Version ${_appVersion.replaceFirst('v', '')}'
            : '';

        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: SystemUiOverlayStyle.light,
          child: Scaffold(
            backgroundColor: A4UColors.bg,
            body: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: Column(
                children: [
                  // ── Navy Header ──
                  _buildProfileHeader(context, userData),

                  // ── Content (overlaps header) ──
                  Transform.translate(
                    offset: const Offset(0, -48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Column(
                        children: [
                          // Summary card
                          Container(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: A4UShadows.raised,
                            ),
                            child: IntrinsicHeight(
                              child: Row(
                                children: [
                                  Expanded(
                                    child: _ProfileStat(
                                      value: '$coursesEnrolled',
                                      label: 'Courses enrolled',
                                    ),
                                  ),
                                  const VerticalDivider(
                                    width: 1,
                                    thickness: 1,
                                    color: A4UColors.border,
                                  ),
                                  Expanded(
                                    child: _ProfileStat(
                                      value: subscriptionActive ? 'Active' : 'Expired',
                                      label: 'Subscription',
                                      color: subscriptionActive
                                          ? A4UColors.tealText
                                          : A4UColors.amberInk,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          // Grouped Menu Card
                          Container(
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: A4UColors.border),
                            ),
                            child: Material(
                              color: Colors.transparent,
                              child: Column(
                                children: [
                                  _buildMenuItem(
                                    context,
                                    Icons.person_outline_rounded,
                                    'Manage profile',
                                    'Name, photo and email',
                                    false,
                                    () {
                                      AdaptiveNavigation.pushNamed(context, '/settings')
                                          .then((_) {
                                        if (mounted) {
                                          setState(() {
                                            _userDataFuture =
                                                Provider.of<AuthService>(context, listen: false)
                                                    .getUserData();
                                          });
                                        }
                                      });
                                    },
                                  ),
                                  const Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: Color(0xFFEEF1F6),
                                  ),
                                  _buildMenuItem(
                                    context,
                                    Icons.groups_outlined,
                                    'Community chat',
                                    'Talk with students and admins',
                                    true,
                                    () {
                                      AdaptiveNavigation.navigateTo(
                                        context: context,
                                        page: const CommunityChatScreen(),
                                      );
                                    },
                                  ),
                                  const Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: Color(0xFFEEF1F6),
                                  ),
                                  _buildMenuItem(
                                    context,
                                    Icons.chat_bubble_outline_rounded,
                                    'Chat with admin',
                                    'Get help with your account',
                                    false,
                                    () {
                                      AdaptiveNavigation.navigateTo(
                                        context: context,
                                        page: const ChatScreen(),
                                      );
                                    },
                                  ),
                                  const Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: Color(0xFFEEF1F6),
                                  ),
                                  _buildMenuItem(
                                    context,
                                    Icons.description_outlined,
                                    'Terms and conditions',
                                    'Content use and copyright',
                                    true,
                                    () {
                                      AdaptiveNavigation.navigateTo(
                                        context: context,
                                        page: const TermsConditionsScreen(),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),

                          _buildLogoutButton(context),
                          if (versionText.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            Text(
                              versionText,
                              style: A4UText.body(12, color: A4UColors.muted),
                            ),
                          ],
                          const SizedBox(height: 110), // room for floating nav
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildProfileHeader(BuildContext context, UserModel? userData) {
    final photoUrl = userData?.photoUrl;
    final hasPhoto = photoUrl != null && photoUrl.isNotEmpty;
    final displayName = userData?.displayName ?? 'User';
    final initial = displayName.trim().isEmpty ? '?' : displayName.trim()[0].toUpperCase();

    return A4UNavyHeader(
      ringLeft: -80,
      ringTop: -60,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 76),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            Text(
              'Profile',
              style: A4UText.heading(17, color: Colors.white, weight: FontWeight.w600),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: 104,
              height: 104,
              child: Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: A4UColors.teal,
                      shape: BoxShape.circle,
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: const BoxDecoration(
                        color: A4UColors.navy,
                        shape: BoxShape.circle,
                      ),
                      child: ClipOval(
                        child: SizedBox(
                          width: 90,
                          height: 90,
                          child: hasPhoto
                              ? Image.network(
                                  photoUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => _AvatarInitialFallback(initial: initial),
                                  loadingBuilder: (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return const Center(
                                      child: CircularProgressIndicator(
                                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                                        strokeWidth: 2,
                                      ),
                                    );
                                  },
                                )
                              : _AvatarInitialFallback(initial: initial),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: -2,
                    bottom: 2,
                    child: Semantics(
                      button: true,
                      label: 'Change photo',
                      child: GestureDetector(
                        onTap: () {
                          AdaptiveNavigation.pushNamed(context, '/settings').then((_) {
                            if (mounted) {
                              setState(() {
                                _userDataFuture =
                                    Provider.of<AuthService>(context, listen: false)
                                        .getUserData();
                              });
                            }
                          });
                        },
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: A4UColors.navy, width: 3),
                          ),
                          child: const Icon(
                            Icons.edit_rounded,
                            size: 14,
                            color: A4UColors.navy,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              displayName,
              textAlign: TextAlign.center,
              style: A4UText.heading(24, color: Colors.white),
            ),
            const SizedBox(height: 2),
            Text(
              userData?.email ?? 'user@example.com',
              textAlign: TextAlign.center,
              style: A4UText.body(14, color: A4UColors.mutedOnDark),
            ),
          ],
        ),
      ),
    );
  }

  // [DISABLED] Student progress tracking removed from the product.
  // Widget _buildProgressCard(int currentStreak, double examReadiness, int totalCoursesCompleted) {
    // return Container(
      // margin: const EdgeInsets.only(bottom: 16),
      // padding: const EdgeInsets.all(16),
      // decoration: BoxDecoration(
        // color: AppColors.surfaceContainerLowest,
        // borderRadius: BorderRadius.circular(12),
        // boxShadow: [
          // BoxShadow(
            // color: Colors.black.withOpacity(0.04),
            // blurRadius: 8,
            // offset: const Offset(0, 2),
          // ),
        // ],
      // ),
      // child: Column(
        // crossAxisAlignment: CrossAxisAlignment.start,
        // children: [
          // Text(
            // 'Learning Progress',
            // style: GoogleFonts.inter(
              // fontSize: 15,
              // fontWeight: FontWeight.w600,
              // color: AppColors.onSurface,
            // ),
          // ),
          // const SizedBox(height: 14),
          // Row(
            // children: [
              // _buildStatItem('🔥', 'Streak', '$currentStreak days'),
              // _buildStatItem('📊', 'Exam Ready', '${examReadiness.round()}%'),
              // _buildStatItem('🎓', 'Completed', '$totalCoursesCompleted'),
            // ],
          // ),
        // ],
      // ),
    // );
  // }

  // [DISABLED] Student progress tracking removed from the product (only used by _buildProgressCard).
  // Widget _buildStatItem(String emoji, String label, String value) {
    // return Expanded(
      // child: Column(
        // children: [
          // Text(emoji, style: const TextStyle(fontSize: 22)),
          // const SizedBox(height: 4),
          // Text(
            // value,
            // style: GoogleFonts.inter(
              // fontSize: 16,
              // fontWeight: FontWeight.w700,
              // color: AppColors.onSurface,
            // ),
          // ),
          // const SizedBox(height: 2),
          // Text(
            // label,
            // style: GoogleFonts.inter(
              // fontSize: 11,
              // fontWeight: FontWeight.w400,
              // color: AppColors.onSurfaceVariant,
            // ),
          // ),
        // ],
      // ),
    // );
  // }

  Widget _buildMenuItem(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    bool teal,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            A4UIconTile(
              icon: icon,
              size: 40,
              radius: 12,
              iconSize: 19,
              background: teal ? A4UColors.tealSoft : A4UColors.blueSoft,
              foreground: teal ? A4UColors.tealText : A4UColors.blueInk,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: A4UText.body(15, weight: FontWeight.w600)),
                  const SizedBox(height: 1),
                  Text(subtitle, style: A4UText.body(12, color: A4UColors.muted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: A4UColors.faint),
          ],
        ),
      ),
    );
  }

  Widget _buildLogoutButton(BuildContext context) {
    return A4UButton(
      label: 'Sign out',
      icon: Icons.logout_rounded,
      variant: A4UButtonVariant.danger,
      height: 52,
      onPressed: _showLogoutDialog,
    );
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({
    required this.value,
    required this.label,
    this.color = A4UColors.navy,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: A4UText.heading(20, color: color, letterSpacing: 0)),
        Text(label, style: A4UText.body(12, color: A4UColors.muted)),
      ],
    );
  }
}

class _AvatarInitialFallback extends StatelessWidget {
  const _AvatarInitialFallback({required this.initial});
  final String initial;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: A4UColors.navyCard,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: A4UText.heading(32, color: A4UColors.tealBright),
      ),
    );
  }
}
