import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../models/content_model.dart';
import '../models/course_model.dart';
import '../models/module_model.dart';
import '../services/firestore_service.dart';
import '../services/content_update_service.dart';
import '../ui/a4u_theme.dart';
import '../utils/logger.dart';
import '../utils/route_transitions.dart';
import '../widgets/custom_bottom_navigation.dart';
import 'content_by_type_screen.dart';

class ContentTypesScreen extends StatefulWidget {
  final CourseModel course;
  final ModuleModel module;
  final bool isExamOverviewMode;

  const ContentTypesScreen({
    super.key,
    required this.course,
    required this.module,
    this.isExamOverviewMode = false,
  });

  @override
  State<ContentTypesScreen> createState() => _ContentTypesScreenState();
}

class _ContentTypesScreenState extends State<ContentTypesScreen> {
  bool _isLoading = true;
  Map<String, List<ContentModel>> _contentByType = {};
  String? _errorMessage;
  int _selectedIndex = 0;
  final _updateService = ContentUpdateService();
  String? _currentUserId;

  /// Set of content-item IDs with unseen updates in this module.
  /// Fetched once on load; refreshed after returning from a child screen.
  Set<String> _unseenItemIds = {};

  @override
  void initState() {
    super.initState();
    _currentUserId = FirebaseAuth.instance.currentUser?.uid;
    _loadContent();

    // Mark module-level docs (non-content) as seen on entry.
    if (_currentUserId != null) {
      _updateService
          .markModuleLevelDocsSeen(
            widget.course.id,
            widget.module.id,
            _currentUserId!,
          )
          .catchError(
            (e) => Logger.w('Failed to mark module-level docs as seen: $e'),
          );
    }
  }

  Future<void> _loadContent() async {
    final firestoreService = Provider.of<FirestoreService>(
      context,
      listen: false,
    );

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      Logger.i(
        "Loading content for module: ${widget.module.id} in course: ${widget.course.id}",
      );

      final contentList = await firestoreService.getModuleContent(
        widget.course.id,
        widget.module.id,
      );

      Logger.i("Loaded ${contentList.length} content items");

      // Group content by type
      final Map<String, List<ContentModel>> groupedContent = {};
      for (var content in contentList) {
        if (!groupedContent.containsKey(content.contentType)) {
          groupedContent[content.contentType] = [];
        }
        groupedContent[content.contentType]!.add(content);
      }

      // Sort each type's content by order
      groupedContent.forEach((type, contents) {
        contents.sort((a, b) => a.order.compareTo(b.order));
      });

      Set<String> unseen = {};
      if (_currentUserId != null) {
        unseen = await _updateService.getUnseenItemIds(
          widget.course.id,
          widget.module.id,
          _currentUserId!,
        );
      }

      if (!mounted) return;
      setState(() {
        _contentByType = groupedContent;
        _unseenItemIds = unseen;
        _isLoading = false;
      });
    } catch (e) {
      Logger.e("Error loading content: $e");
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  /// Re-fetch only the unseen item IDs (lighter than full content reload).
  Future<void> _refreshUnseenIds() async {
    if (_currentUserId == null) return;
    try {
      final unseen = await _updateService.getUnseenItemIds(
        widget.course.id,
        widget.module.id,
        _currentUserId!,
      );
      if (mounted) {
        setState(() => _unseenItemIds = unseen);
      }
    } catch (e) {
      Logger.w('Failed to refresh unseen IDs: $e');
    }
  }

  /// Whether a content-type card should show a "New" badge.
  /// True if ANY of its child items are unseen (and not optimistically seen).
  bool _hasUpdateBadgeForType(List<ContentModel> contents) {
    return contents.any((c) =>
        _unseenItemIds.contains(c.id) && !_updateService.isItemSeen(c.id));
  }

  IconData _getIconForContentType(String type) {
    switch (type.toLowerCase()) {
      case 'video':
        return Icons.play_arrow_rounded;
      case 'pdf':
        return Icons.description_outlined;
      case 'audio':
        return Icons.headphones_outlined;
      case 'image':
        return Icons.image_outlined;
      case 'link':
        return Icons.link_rounded;
      case 'text':
        return Icons.article_outlined;
      default:
        return Icons.description_outlined;
    }
  }

  (Color bg, Color fg) _getTileColors(String type) {
    switch (type.toLowerCase()) {
      case 'pdf':
        return (A4UColors.pdfSoft, A4UColors.pdfInk);
      case 'image':
        return (A4UColors.blueSoft, A4UColors.blueInk);
      case 'audio':
        return (A4UColors.tealSoft, A4UColors.tealText);
      case 'link':
        return (A4UColors.amberSoft, A4UColors.amberInk);
      default:
        return (A4UColors.blueSoft, A4UColors.blueInk);
    }
  }

  String _getDisplayNameForContentType(String type) {
    switch (type.toLowerCase()) {
      case 'video':
        return 'Videos';
      case 'pdf':
        return 'PDFs';
      case 'audio':
        return 'Audio';
      case 'image':
        return 'Images';
      case 'link':
        return 'Links';
      case 'text':
        return 'Documents';
      default:
        return type.toUpperCase();
    }
  }

  static String _itemsLabel(int n) => '$n ${n == 1 ? 'item' : 'items'}';

  void _openContentType(String type) {
    AppNavigator.navigateTo(
      context: context,
      page: ContentByTypeScreen(
        course: widget.course,
        module: widget.module,
        contentType: type,
        displayName: _getDisplayNameForContentType(type),
        isExamOverviewMode: widget.isExamOverviewMode,
      ),
    ).then((_) async {
      if (!mounted) return;
      await _refreshUnseenIds();
    });
  }

  String _buildSummarySubtitle(int total) {
    final labels = <String>[];
    if (_contentByType.containsKey('video')) labels.add('videos');
    if (_contentByType.containsKey('pdf')) labels.add('PDFs');
    if (_contentByType.containsKey('image')) labels.add('images');
    for (final key in _contentByType.keys) {
      if (key != 'video' && key != 'pdf' && key != 'image') {
        labels.add(_getDisplayNameForContentType(key).toLowerCase());
      }
    }
    if (labels.isEmpty) return 'No resources yet';
    final joined = labels.length == 1
        ? labels.first
        : '${labels.sublist(0, labels.length - 1).join(', ')} and ${labels.last}';
    return '$total ${total == 1 ? 'resource' : 'resources'} across $joined';
  }

  @override
  Widget build(BuildContext context) {
    final total = _contentByType.values.fold<int>(0, (sum, list) => sum + list.length);
    final videoList = _contentByType['video'];

    // Order secondary types: PDFs, Images, then any remaining types
    final secondaryKeys = <String>[
      if (_contentByType.containsKey('pdf')) 'pdf',
      if (_contentByType.containsKey('image')) 'image',
      ..._contentByType.keys.where((k) => k != 'video' && k != 'pdf' && k != 'image'),
    ];

    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: A4UColors.bg,
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: _isLoading
              ? Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: A4UBreadcrumbBar(
                        onBack: () => Navigator.of(context).pop(),
                        trail: [widget.course.title],
                        current: widget.module.title,
                      ),
                    ),
                    const Expanded(
                      child: Center(
                        child: CircularProgressIndicator(color: A4UColors.teal),
                      ),
                    ),
                  ],
                )
              : _errorMessage != null
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 130),
                      child: Column(
                        children: [
                          A4UBreadcrumbBar(
                            onBack: () => Navigator.of(context).pop(),
                            trail: [widget.course.title],
                            current: widget.module.title,
                          ),
                          Expanded(
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const A4UIconTile(
                                    icon: Icons.error_outline_rounded,
                                    size: 64,
                                    radius: 20,
                                    iconSize: 30,
                                    background: A4UColors.redSoft,
                                    foreground: A4UColors.redInk,
                                  ),
                                  const SizedBox(height: 16),
                                  Text('Error loading content', style: A4UText.heading(20)),
                                  const SizedBox(height: 8),
                                  Text(
                                    _errorMessage!,
                                    textAlign: TextAlign.center,
                                    style: A4UText.body(14, color: A4UColors.muted),
                                  ),
                                  const SizedBox(height: 24),
                                  A4UButton(
                                    label: 'Retry',
                                    icon: Icons.refresh_rounded,
                                    height: 50,
                                    onPressed: _loadContent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 130),
                      children: [
                        A4UBreadcrumbBar(
                          onBack: () => Navigator.of(context).pop(),
                          trail: [widget.course.title],
                          current: widget.module.title,
                        ),
                        const SizedBox(height: 24),
                        Text(
                          widget.module.title,
                          style: A4UText.heading(30, letterSpacing: -0.6),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _buildSummarySubtitle(total),
                          style: A4UText.body(15, color: A4UColors.muted),
                        ),
                        const SizedBox(height: 24),
                        if (_contentByType.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.fromLTRB(24, 32, 24, 28),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(color: A4UColors.border),
                            ),
                            child: Column(
                              children: [
                                const A4UIconTile(
                                  icon: Icons.folder_open_rounded,
                                  size: 64,
                                  radius: 20,
                                  iconSize: 30,
                                  background: A4UColors.fill,
                                  foreground: A4UColors.muted,
                                ),
                                const SizedBox(height: 16),
                                Text('No content available', style: A4UText.heading(19)),
                                const SizedBox(height: 6),
                                Text(
                                  'This module doesn’t have any content yet.',
                                  textAlign: TextAlign.center,
                                  style: A4UText.body(14, color: A4UColors.muted),
                                ),
                              ],
                            ),
                          )
                        else ...[
                          // ── Videos feature card ──
                          if (videoList != null && videoList.isNotEmpty) ...[
                            _buildVideosFeatureCard(videoList),
                            const SizedBox(height: 12),
                          ],

                          // ── Other content types in 2-column rows ──
                          for (var i = 0; i < secondaryKeys.length; i += 2) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: _buildSmallTile(
                                    secondaryKeys[i],
                                    _contentByType[secondaryKeys[i]]!,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                if (i + 1 < secondaryKeys.length)
                                  Expanded(
                                    child: _buildSmallTile(
                                      secondaryKeys[i + 1],
                                      _contentByType[secondaryKeys[i + 1]]!,
                                    ),
                                  )
                                else
                                  const Expanded(child: SizedBox.shrink()),
                              ],
                            ),
                            if (i + 2 < secondaryKeys.length) const SizedBox(height: 12),
                          ],
                        ],
                      ],
                    ),
        ),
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
    );
  }

  Widget _buildVideosFeatureCard(List<ContentModel> contents) {
    final showBadge = _hasUpdateBadgeForType(contents);
    return A4UTappable(
      onTap: () => _openContentType('video'),
      radius: 24,
      color: A4UColors.navy,
      child: SizedBox(
        height: 168,
        child: Stack(
          children: [
            const Positioned(
              right: -30,
              bottom: -60,
              child: A4UDecorRing(size: 180, filled: true, color: Color(0x2912B3A0)),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const A4UIconTile(
                        icon: Icons.play_arrow_rounded,
                        size: 48,
                        radius: 15,
                        iconSize: 26,
                        background: A4UColors.teal,
                        foreground: A4UColors.tealInk,
                      ),
                      const Spacer(),
                      if (showBadge) ...[
                        const A4UPill(
                          'New',
                          background: A4UColors.teal,
                          foreground: A4UColors.tealInk,
                          fontSize: 11,
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        _itemsLabel(contents.length),
                        style: A4UText.body(13, color: A4UColors.mutedOnDark),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    'Videos',
                    style: A4UText.heading(22, color: Colors.white, letterSpacing: 0),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Watch the lectures for this module',
                    style: A4UText.body(14, color: A4UColors.mutedOnDark),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSmallTile(String type, List<ContentModel> contents) {
    final showBadge = _hasUpdateBadgeForType(contents);
    final (bg, fg) = _getTileColors(type);
    return A4UTappable(
      onTap: () => _openContentType(type),
      radius: 22,
      shadow: A4UShadows.card,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              A4UIconTile(
                icon: _getIconForContentType(type),
                size: 46,
                iconSize: 22,
                background: bg,
                foreground: fg,
              ),
              const Spacer(),
              if (showBadge)
                const A4UPill(
                  'New',
                  fontSize: 11,
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            _getDisplayNameForContentType(type),
            style: A4UText.heading(17),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            _itemsLabel(contents.length),
            style: A4UText.body(13, color: A4UColors.muted),
          ),
        ],
      ),
    );
  }
}
