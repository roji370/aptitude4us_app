import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/course_model.dart';
import '../models/user_model.dart';
import '../providers/session_provider.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/content_update_service.dart';
import '../ui/a4u_theme.dart';
import '../utils/logger.dart';
// [DISABLED] Student progress tracking removed from the product.
// import '../services/progress_service.dart';
// import '../models/progress_models.dart';
// import '../providers/progress_provider.dart';
import '../utils/route_transitions.dart';
import '../utils/tab_notifier.dart';
import '../widgets/protected_course_content.dart';

import 'chat_screen.dart';
import 'module_list_screen.dart';

class AssignedCoursesScreen extends StatefulWidget {
  const AssignedCoursesScreen({super.key});

  @override
  State<AssignedCoursesScreen> createState() => _AssignedCoursesScreenState();
}

class _AssignedCoursesScreenState extends State<AssignedCoursesScreen> {
  // ── Resolved data fields (no FutureBuilders needed) ──
  UserModel? _user;
  List<CourseModel> _courses = [];
  bool _isLoading = true;
  bool _hasLoadedData = false;
  int _totalAssignedCourses = 0;

  // ── Concurrency / freshness ──
  int _loadToken = 0;
  int _loadedGeneration = -1;

  final ContentUpdateService _updateService = ContentUpdateService();
  final Map<String, int> _moduleCounts = {};

  // Search functionality
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // [DISABLED] Student progress tracking removed from the product.
  // // ── Progress tracking — reads from ProgressProvider ──
  // // Updated each build via context.watch; no local subscriptions.
  // Map<String, CourseProgress> _courseProgressMap = {};
  // double _examReadiness = 0;
  // int _currentStreak = 0;

  @override
  void initState() {
    super.initState();
    Logger.i("🚀 AssignedCoursesScreen: initState called");

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_hasLoadedData) {
        _loadedGeneration =
            context.read<SessionProvider>().dataGeneration;
        _loadData();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // ── Silent reload on generation change ──

  /// Called from build() when dataGeneration changes after data has already
  /// been loaded once. Reloads without showing a spinner. On failure,
  /// restores the previous generation so the next bump retries.
  ///
  /// No explicit retry cap: generation bumps only come from
  /// [SessionProvider.refreshAll] (stale-resume ≥15 min) or explicit
  /// pull-to-refresh, so the natural cadence is at most ~1 retry per
  /// resume cycle. If this ever changes (e.g., a push notification bumps
  /// generation), add a cap here.
  Future<void> _silentReload(int generation) async {
    final previousGeneration = _loadedGeneration;
    _loadedGeneration = generation; // set before await to prevent re-entry
    final success = await _loadData(silent: true);
    if (!success && mounted && _loadedGeneration == generation) {
      _loadedGeneration = previousGeneration;
    }
  }

  // ── Data loading ──

  /// Returns true on success, false on failure.
  ///
  /// [silent]: don't show loading spinner (used by _silentReload).
  /// [force]: bypass the _hasLoadedData guard (used by pull-to-refresh).
  Future<bool> _loadData({bool silent = false, bool force = false}) async {
    if (!mounted) return false;
    if (!silent && !force && _hasLoadedData) return true;

    final thisLoadToken = ++_loadToken;

    if (!silent && !force) {
      setState(() { _isLoading = true; });
    }

    final authService = Provider.of<AuthService>(context, listen: false);
    final firestoreService =
        Provider.of<FirestoreService>(context, listen: false);

    try {
      // On pull-to-refresh, refresh claims to pick up new assignments.
      // Uses the shared 60s cooldown so rapid pulls don't spam Firebase.
      if (force) {
        try {
          await authService.refreshClaimsIfAllowed();
        } catch (e) {
          Logger.w('Token refresh on pull-to-refresh failed (non-fatal): $e');
        }
      }

      final assignedCourseIds = await authService.getAssignedCourseIds();
      Logger.i("📚 Assigned course IDs: $assignedCourseIds");

      late UserModel? user;
      late List<CourseModel> courses;
      late int totalCount;

      if (assignedCourseIds.isNotEmpty) {
        // Parallel fetches: user data, published courses, and total count.
        // Count query has catchError — cosmetic only; used to detect
        // inactive courses (totalAssigned > publishedAssigned). The
        // fallback (assignedCourseIds.length from claims) may differ from
        // the Firestore doc count if claims contain stale/orphaned IDs,
        // but this only matters during a transient Firestore failure and
        // only affects whether the "inactive courses" banner shows.
        final results = await Future.wait([
          authService.getUserData(),
          firestoreService.getPublishedAssignedCourses(assignedCourseIds),
          firestoreService
              .getAssignedCourses(assignedCourseIds)
              .then((c) => c.length)
              .catchError((_) => assignedCourseIds.length),
        ]);
        user = results[0] as UserModel?;
        courses = results[1] as List<CourseModel>;
        totalCount = results[2] as int;
      } else {
        Logger.w("⚠️ No courses assigned to this user");
        user = await authService.getUserData();
        courses = [];
        totalCount = 0;
      }

      // Stale-load guard: discard if a newer load was started
      if (!mounted || thisLoadToken != _loadToken) return false;

      setState(() {
        _user = user;
        _courses = courses;
        _totalAssignedCourses = totalCount;
        _isLoading = false;
        _hasLoadedData = true;
      });

      // Kick off badge refresh and module count fetch in the background.
      if (user != null && courses.isNotEmpty) {
        final courseIds = courses.map((c) => c.id).toList();
        // Badge refresh (concurrency-capped, fires ValueNotifier updates)
        unawaited(
          _updateService.refreshAllCourseBadges(courseIds, user.uid),
        );
        // Module counts — one query per course, results cached in _moduleCounts.
        // This replaces the old per-card FutureBuilder that re-fetched on every
        // rebuild. Errors are swallowed (card falls back to 0).
        unawaited(
          Future.wait(
            courses.map((c) => firestoreService.getModules(c.id).then(
              (modules) {
                if (mounted) {
                  setState(() {
                    _moduleCounts[c.id] = modules.length;
                  });
                }
              },
            ).catchError((_) {})),
          ),
        );
      }

      return true;
    } catch (e) {
      Logger.e("Error loading data: $e");
      if (!mounted || thisLoadToken != _loadToken) return false;
      if (!silent) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error: ${e.toString()}')));
      }
      setState(() { _isLoading = false; _hasLoadedData = true; });
      return false;
    }
  }

  // Course tile — A4U redesign (2-column grid)
  Widget _buildModernCourseCard(
    CourseModel course,
    BuildContext context,
    String userId,
    int index,
  ) {
    final alt = index.isOdd;
    final moduleCount = _moduleCounts[course.id] ?? 0;

    return ValueListenableBuilder<bool>(
      valueListenable: _updateService.courseBadgeNotifier(course.id),
      builder: (context, hasUpdate, _) {
        return A4UTappable(
          onTap: () {
            AppNavigator.navigateTo(
              context: context,
              page: ModuleListScreen(course: course),
            ).then((_) {
              if (!mounted) return;
              // Zero-read memory derivation: re-compute badge from the
              // last server refresh's unseen set minus items seen this
              // session. No Firestore reads.
              _updateService.refreshCourseBadgeFromMemory(course.id);
            });
          },
          shadow: A4UShadows.card,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  A4UIconTile(
                    icon: Icons.school_outlined,
                    size: 42,
                    radius: 13,
                    background: alt ? A4UColors.tealSoft : A4UColors.blueSoft,
                    foreground: alt ? A4UColors.tealText : A4UColors.blueInk,
                  ),
                  const Spacer(),
                  if (hasUpdate)
                    const A4UPill(
                      'Updated',
                      fontSize: 11,
                      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    ),
                ],
              ),
              const Spacer(),
              Text(
                course.title,
                style: A4UText.heading(15),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                '$moduleCount ${moduleCount == 1 ? 'module' : 'modules'}',
                style: A4UText.body(13, color: A4UColors.muted),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Manual refresh button handler. Uses the same _loadData(force: true)
  /// path as pull-to-refresh, which calls refreshClaimsIfAllowed internally.
  Future<void> _refreshAccountData() async {
    await _loadData(force: true);
  }

  Widget _buildEmptyCoursesState(Size screenSize, List<CourseModel> courses) {
    // Determine if courses exist but are inactive vs no courses at all
    final bool hasInactiveCourses = _totalAssignedCourses > courses.length;

    final title = hasInactiveCourses ? 'Courses temporarily inactive' : 'No courses yet';
    final message = hasInactiveCourses
        ? 'Your assigned courses are currently inactive for updates and improvements. They will be available again soon.'
        : 'Your administrator or instructor will assign courses to your account. They’ll appear here as soon as they do.';
    final hint = hasInactiveCourses
        ? 'Please check back later or contact your instructor for updates.'
        : 'Need help? Contact your administrator';

    return CustomPaint(
      painter: _DashedBorderPainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        child: Column(
          children: [
            SizedBox(
              width: 96,
              height: 96,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Transform.rotate(
                      angle: -0.14,
                      child: Container(
                        decoration: BoxDecoration(
                          color: hasInactiveCourses ? A4UColors.amberSoft : A4UColors.blueSoft,
                          borderRadius: BorderRadius.circular(28),
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: A4UColors.navy,
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Icon(
                        hasInactiveCourses ? Icons.schedule_rounded : Icons.school_outlined,
                        size: 40,
                        color: A4UColors.tealBright,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Text(title, style: A4UText.heading(20), textAlign: TextAlign.center),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: A4UText.body(14, color: A4UColors.muted, height: 1.55),
            ),
            const SizedBox(height: 20),
            A4UButton(
              label: hasInactiveCourses ? hint : 'Contact your administrator',
              icon: hasInactiveCourses
                  ? Icons.info_outline_rounded
                  : Icons.chat_bubble_outline_rounded,
              height: 50,
              onPressed: () {
                AppNavigator.navigateTo(
                  context: context,
                  page: const ChatScreen(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoSearchResults() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFC9D1DF)),
      ),
      child: Column(
        children: [
          const A4UIconTile(
            icon: Icons.search_off_rounded,
            size: 72,
            radius: 22,
            iconSize: 32,
            background: A4UColors.fill,
            foreground: A4UColors.muted,
          ),
          const SizedBox(height: 18),
          Text('No courses found', style: A4UText.heading(20), textAlign: TextAlign.center),
          const SizedBox(height: 10),
          Text(
            'No courses match "${_searchController.text}"',
            textAlign: TextAlign.center,
            style: A4UText.body(14, color: A4UColors.muted, height: 1.5),
          ),
          const SizedBox(height: 20),
          A4UButton(
            label: 'Clear search',
            icon: Icons.clear_rounded,
            height: 48,
            variant: A4UButtonVariant.outline,
            onPressed: () {
              setState(() {
                _searchController.clear();
                _searchQuery = '';
              });
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // [DISABLED] Student progress tracking removed from the product.
    // // Read progress data from the centralized provider (auth-aware).
    // final progressProvider = context.watch<ProgressProvider>();
    // _courseProgressMap = progressProvider.courseProgressMap;
    // _currentStreak = progressProvider.currentStreak;
    // _examReadiness = progressProvider.examReadiness;

    // Track data generation — triggers silent reload on stale-resume.
    final dataGeneration = context.select<SessionProvider, int>(
      (s) => s.dataGeneration,
    );

    if (_hasLoadedData && dataGeneration != _loadedGeneration) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _hasLoadedData && dataGeneration != _loadedGeneration) {
          _silentReload(dataGeneration);
        }
      });
    }

    return Scaffold(
      backgroundColor: A4UColors.bg,
      body: ProtectedCourseContent(
        contentTitle: 'Course Library',
        showLoadingSpinner: false,
        child: _isLoading
            ? Container(
                color: A4UColors.bg,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const CircularProgressIndicator(color: A4UColors.teal),
                      const SizedBox(height: 16),
                      Text('Loading courses...', style: A4UText.body(14, color: A4UColors.muted)),
                    ],
                  ),
                ),
              )
            : SafeArea(
                bottom: false,
                child: RefreshIndicator(
                  onRefresh: () => _loadData(force: true),
                  color: A4UColors.teal,
                  child: _user == null
                      ? Center(
                          child: Text('No user data available.', style: A4UText.body(14, color: A4UColors.muted)),
                        )
                      : _buildCourseList(),
                ),
              ),
      ),
    );
  }

  /// Main course list UI — extracted from the old nested FutureBuilders.
  /// Now reads from resolved fields (_user, _courses) instead of Futures.
  Widget _buildCourseList() {
    final user = _user!;
    final courses = List<CourseModel>.from(_courses);

    // Sort courses: pinned first, then alphabetically within each group
    courses.sort((a, b) {
      if (a.isPinned && !b.isPinned) return -1;
      if (!a.isPinned && b.isPinned) return 1;
      return a.title.toLowerCase().compareTo(b.title.toLowerCase());
    });

    // Filter courses based on search query
    final filteredCourses = _searchQuery.isEmpty
        ? courses
        : courses
            .where((course) =>
                course.title.toLowerCase().contains(_searchQuery))
            .toList();

    // Get first name from display name
    final firstName = user.displayName.split(' ').first;

    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : (hour < 17 ? 'Good afternoon' : 'Good evening');
    const days = [
      'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'
    ];
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June', 'July',
      'August', 'September', 'October', 'November', 'December'
    ];
    final now = DateTime.now();
    final dateLabel =
        '${days[now.weekday - 1]}, ${now.day} ${months[now.month - 1]}'.toUpperCase();

    final hasPhoto = user.photoUrl != null && user.photoUrl!.isNotEmpty;
    final isEmpty = filteredCourses.isEmpty;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        // Dismiss keyboard when tapping outside
        FocusScope.of(context).unfocus();
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            sliver: SliverList.list(
              children: [
                // ── Top bar ──
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [
                          BoxShadow(color: Color(0x140B1530), blurRadius: 8, offset: Offset(0, 2))
                        ],
                      ),
                      child: Image.asset(
                        'assets/images/logo_mark.png',
                        width: 32,
                        height: 22,
                        fit: BoxFit.contain,
                      ),
                    ),
                    const SizedBox(width: 10),
                    const A4UWordmark(),
                    const Spacer(),
                    if (hasPhoto)
                      A4UAvatar(
                        image: NetworkImage(user.photoUrl!),
                        onTap: () => activeTabNotifier.value = 1,
                      )
                    else
                      _FallbackAvatar(
                        name: user.displayName,
                        onTap: () => activeTabNotifier.value = 1,
                      ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Greeting ──
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dateLabel,
                            style: A4UText.body(13,
                                color: A4UColors.muted,
                                weight: FontWeight.w500,
                                letterSpacing: 0.4),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$greeting, $firstName',
                            style: A4UText.heading(26, height: 1.15),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    A4USquareButton(
                      icon: Icons.refresh_rounded,
                      tooltip: 'Refresh courses',
                      outlined: true,
                      onTap: _refreshAccountData,
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Search ──
                if (courses.isNotEmpty) ...[
                  Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: A4UColors.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.search_rounded, size: 21, color: A4UColors.muted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (value) {
                              setState(() {
                                _searchQuery = value.toLowerCase();
                              });
                            },
                            textInputAction: TextInputAction.search,
                            style: A4UText.body(15),
                            cursorColor: A4UColors.teal,
                            decoration: InputDecoration(
                              isCollapsed: true,
                              border: InputBorder.none,
                              hintText: 'Search courses, modules, OSCE…',
                              hintStyle: A4UText.body(15, color: A4UColors.muted),
                            ),
                          ),
                        ),
                        if (_searchQuery.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _searchController.clear();
                                _searchQuery = '';
                              });
                            },
                            child: const Icon(Icons.clear_rounded, size: 20, color: A4UColors.muted),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // ── Section header ──
                Row(
                  children: [
                    Text('Your courses', style: A4UText.heading(19)),
                    const Spacer(),
                    A4UPill(
                      '${filteredCourses.length} enrolled',
                      fontSize: 13,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      background: isEmpty ? A4UColors.chip : A4UColors.tealSoft,
                      foreground: isEmpty ? A4UColors.muted : A4UColors.tealText,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),

          // ── Course grid / empty state ──
          if (isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverToBoxAdapter(
                child: _searchQuery.isNotEmpty
                    ? _buildNoSearchResults()
                    : _buildEmptyCoursesState(MediaQuery.of(context).size, courses),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid.builder(
                itemCount: filteredCourses.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent: 140,
                ),
                itemBuilder: (context, index) {
                  return _buildModernCourseCard(
                    filteredCourses[index],
                    context,
                    user.uid,
                    index,
                  );
                },
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
    );
  }
}

/// Avatar shown when the user has no profile photo: teal-tinted initial.
class _FallbackAvatar extends StatelessWidget {
  const _FallbackAvatar({required this.name, this.onTap});
  final String name;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: A4UColors.tealSoft,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [
            BoxShadow(color: Color(0x1A0B1530), blurRadius: 8, offset: Offset(0, 2))
          ],
        ),
        child: Text(initial, style: A4UText.heading(17, color: A4UColors.tealText)),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(24));
    canvas.drawRRect(rrect, Paint()..color = Colors.white);
    final path = Path()..addRRect(rrect.deflate(0.5));
    final paint = Paint()
      ..color = const Color(0xFFC9D1DF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
