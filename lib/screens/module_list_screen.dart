import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/course_model.dart';
import '../models/module_model.dart';
// [DISABLED] Student progress tracking removed from the product.
// import '../models/progress_models.dart';
import '../services/auth_service.dart';
import '../services/firestore_service.dart';
import '../services/content_update_service.dart';
// [DISABLED] Student progress tracking removed from the product.
// import '../providers/progress_provider.dart';
import '../ui/a4u_theme.dart';
import '../utils/logger.dart';
import '../utils/route_transitions.dart';
import '../widgets/custom_bottom_navigation.dart';
import 'content_types_screen.dart';

class ModuleListScreen extends StatefulWidget {
  final CourseModel course;
  final bool isExamOverviewMode; // True when navigating from first-time login

  const ModuleListScreen({
    super.key, 
    required this.course,
    this.isExamOverviewMode = false,
  });

  @override
  State<ModuleListScreen> createState() => _ModuleListScreenState();
}

class _ModuleListScreenState extends State<ModuleListScreen> {
  Future<List<ModuleModel>> _modulesFuture = Future.value([]);
  bool _isLoading = true;
  int _selectedIndex = 0;
  Map<String, dynamic> _customClaims = {};
  int _totalModulesCount = 0;
  final ContentUpdateService _updateService = ContentUpdateService();
  String? _currentUserId;
  // Incremented after returning from ContentTypesScreen to force re-fetch.
  int _refreshKey = 0;

  @override
  void initState() {
    super.initState();
    _loadUserClaimsAndModules();
  }

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _loadUserClaimsAndModules() async {
    final authService = Provider.of<AuthService>(context, listen: false);
    final firestoreService = Provider.of<FirestoreService>(
      context,
      listen: false,
    );

    setState(() {
      _isLoading = true;
    });

    try {
      // Get current user ID
      _currentUserId = authService.currentUser?.uid;

      // [COMMENTED OUT] Exam overview mode claims bypass removed — no longer required.
      // if (widget.isExamOverviewMode) {
      //   Logger.i('ExamOverviewMode: skipping claims check, fetching modules directly');
      //   final courseId = widget.course.id;
      //   setState(() {
      //     _modulesFuture = firestoreService.getPublishedModules(courseId);
      //   });
      //   await _modulesFuture;
      //   return;
      // }

      // Get custom claims to check for module access permissions
      _customClaims = await authService.getCustomClaims();
      Logger.d("Custom claims: $_customClaims");

      // Check if the course is in the user's assigned courses
      final assignedCourseIds = await authService.getAssignedCourseIds();
      final courseId = widget.course.id;

      if (!assignedCourseIds.contains(courseId)) {
        Logger.w("Warning: User does not have this course in their claims");
      }

      // Check if there's specific module permissions in the claims
      // assignedModules can be a Map (per-course module restrictions),
      // an empty List [] (no restrictions), or null.
      final rawAssignedModules = _customClaims['assignedModules'];
      Map<String, dynamic>? assignedModules;
      if (rawAssignedModules is Map<String, dynamic>) {
        assignedModules = rawAssignedModules;
      } else if (rawAssignedModules is Map) {
        assignedModules = Map<String, dynamic>.from(rawAssignedModules);
      }
      // If it's a List (e.g. empty []) or null, assignedModules stays null
      // meaning no per-module filtering — show all published modules.
      List<String>? allowedModuleIds;

      if (assignedModules != null && assignedModules.containsKey(courseId)) {
        // Get specific modules allowed for this course
        var moduleData = assignedModules[courseId];
        if (moduleData is List) {
          allowedModuleIds = moduleData.cast<String>();
        } else if (moduleData is Map) {
          allowedModuleIds = moduleData.keys.toList().cast<String>();
        }

        Logger.d("Allowed module IDs from claims: $allowedModuleIds");
      }

      // Fetch published modules
      setState(() {
        _modulesFuture = firestoreService.getPublishedModules(courseId);
      });

      final modules = await _modulesFuture;
      
      // Also check total modules count to distinguish between no modules vs inactive modules
      try {
        final allModules = await firestoreService.getModules(courseId);
        _totalModulesCount = allModules.length;
        Logger.d("Total modules: $_totalModulesCount, Published modules: ${modules.length}");
      } catch (e) {
        Logger.w("Could not fetch total modules count: $e");
        _totalModulesCount = modules.length;
      }

      // If we have specific module permissions, we should filter the modules
      if (allowedModuleIds != null && allowedModuleIds.isNotEmpty) {
        Logger.i("Filtering modules by claims permissions");
        final filteredModules =
            modules
                .where((module) => allowedModuleIds!.contains(module.id))
                .toList();

        // Update the future to return the filtered modules
        setState(() {
          _modulesFuture = Future.value(filteredModules);
        });
      }

      // Mark course-level docs as seen on entry
      if (_currentUserId != null) {
        _updateService
            .markCourseLevelDocsSeen(widget.course.id, _currentUserId!)
            .catchError(
              (e) => Logger.w('Failed to mark course-level docs as seen: $e'),
            );
      }
    } catch (e) {
      Logger.e("Error loading custom claims and modules: $e");
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }




  Widget _buildEmptyModulesState(Size screenSize) {
    // Determine if modules exist but are inactive vs no modules at all
    final bool hasInactiveModules = _totalModulesCount > 0;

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
          A4UIconTile(
            icon: hasInactiveModules ? Icons.schedule_rounded : Icons.menu_book_outlined,
            size: 72,
            radius: 22,
            iconSize: 32,
            background: hasInactiveModules ? A4UColors.amberSoft : A4UColors.blueSoft,
            foreground: hasInactiveModules ? A4UColors.amberInk : A4UColors.blueInk,
          ),
          const SizedBox(height: 18),
          Text(
            hasInactiveModules ? 'Modules currently inactive' : 'No modules available',
            style: A4UText.heading(20),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            hasInactiveModules
                ? 'This course has modules, but they are currently not active. The modules may be scheduled for future release or are temporarily unavailable.'
                : 'This course doesn\'t have any modules yet. New modules will appear here when they become available.',
            style: A4UText.body(14, color: A4UColors.muted, height: 1.55),
            textAlign: TextAlign.center,
          ),
          if (hasInactiveModules) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: A4UColors.amberSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.info_outline_rounded, size: 16, color: A4UColors.amberInk),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Contact your instructor for more information about when these modules will be available.',
                      style: A4UText.body(12.5, color: A4UColors.amberInk, weight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Navy course header (back button, course icon, title, meta line).
  Widget _buildCourseHeader(String meta) {
    return A4UNavyHeader(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              A4USquareButton.back(
                dark: true,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              const A4UIconTile(
                icon: Icons.school_outlined,
                size: 60,
                radius: 18,
                iconSize: 28,
                background: Colors.white,
                foreground: A4UColors.navy,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.course.title,
                      style: A4UText.heading(26, color: Colors.white),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(meta, style: A4UText.body(14, color: A4UColors.mutedOnDark)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    // [DISABLED] Student progress tracking removed from the product.
    // // Read course progress from centralized provider
    // final courseProgress = context.select<ProgressProvider, CourseProgress?>(
    //   (p) => p.courseProgress(widget.course.id),
    // );

    return PopScope(
      canPop: true, // [CHANGED] Exam overview mode no longer blocks back navigation
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: A4UColors.bg,
          extendBody: true,
          body: _isLoading
              ? Column(
                  children: [
                    _buildCourseHeader(''),
                    const Expanded(
                      child: Center(
                        child: CircularProgressIndicator(color: A4UColors.teal),
                      ),
                    ),
                  ],
                )
              : FutureBuilder<List<ModuleModel>>(
                  future: _modulesFuture,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return Column(
                        children: [
                          _buildCourseHeader(''),
                          const Expanded(
                            child: Center(
                              child: CircularProgressIndicator(color: A4UColors.teal),
                            ),
                          ),
                        ],
                      );
                    }

                    if (snapshot.hasError) {
                      return Column(
                        children: [
                          _buildCourseHeader(''),
                          Expanded(
                            child: Center(
                              child: Text(
                                'Error: ${snapshot.error}',
                                style: A4UText.body(14, color: A4UColors.muted),
                              ),
                            ),
                          ),
                        ],
                      );
                    }

                    final modules = snapshot.data ?? [];
                    // Sort modules alphabetically by title
                    modules.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

                    final n = modules.length;
                    final meta = '$n ${n == 1 ? 'module' : 'modules'}';

                    return CustomScrollView(
                      physics: const BouncingScrollPhysics(),
                      slivers: [
                        SliverToBoxAdapter(child: _buildCourseHeader(meta)),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
                          sliver: SliverToBoxAdapter(
                            child: Text('Modules', style: A4UText.heading(19)),
                          ),
                        ),
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 130),
                          sliver: modules.isEmpty
                              ? SliverToBoxAdapter(child: _buildEmptyModulesState(screenSize))
                              : SliverList.separated(
                                  itemCount: modules.length,
                                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                                  itemBuilder: (_, index) =>
                                      _buildModernModuleCard(modules[index], index),
                                ),
                        ),
                      ],
                    );
                  },
                ),
          // [CHANGED] Always show bottom navigation
          bottomNavigationBar: CustomBottomNavigation(
            selectedIndex: _selectedIndex,
            onTap: (index) {
              setState(() {
                _selectedIndex = index;
              });
              CustomBottomNavigation.handleNavigation(context, index);
            },
          ),
        ),
      ),
    );
  }

  /// Build module row — A4U redesign.
  Widget _buildModernModuleCard(ModuleModel module, int index) {
    final alt = index.isOdd;

    return FutureBuilder<bool>(
      key: ValueKey('${module.id}_$_refreshKey'),
      future: _currentUserId != null
          ? _updateService.hasModuleUpdate(
              widget.course.id,
              module.id,
              _currentUserId!,
            )
          : Future.value(false),
      builder: (context, snapshot) {
        final hasUpdate = snapshot.data ?? false;

        return A4UTappable(
          onTap: () {
            AppNavigator.navigateTo(
              context: context,
              page: ContentTypesScreen(
                course: widget.course,
                module: module,
                isExamOverviewMode: widget.isExamOverviewMode,
              ),
            ).then((_) {
              if (!mounted) return;
              _refreshKey++;
              setState(() {});
            });
          },
          shadow: A4UShadows.card,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              A4UIconTile(
                size: 48,
                radius: 15,
                background: alt ? A4UColors.tealSoft : A4UColors.blueSoft,
                child: Text(
                  (index + 1).toString().padLeft(2, '0'),
                  style: A4UText.heading(
                    18,
                    weight: FontWeight.w800,
                    color: alt ? A4UColors.tealText : A4UColors.blueInk,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            module.title,
                            style: A4UText.heading(16),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (hasUpdate) ...[
                          const SizedBox(width: 8),
                          const A4UPill(
                            'New',
                            fontSize: 11,
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Module ${index + 1}',
                      style: A4UText.body(13, color: A4UColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const A4UIconTile(
                icon: Icons.chevron_right_rounded,
                size: 32,
                radius: 10,
                background: A4UColors.fill,
                foreground: A4UColors.navy,
                iconSize: 20,
              ),
            ],
          ),
        );
      },
    );
  }
}