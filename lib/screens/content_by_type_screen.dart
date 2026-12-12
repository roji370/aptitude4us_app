import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import '../models/content_model.dart';
import '../models/course_model.dart';
import '../models/module_model.dart';
import '../services/content_update_service.dart';
import '../services/firestore_service.dart';
import '../ui/a4u_theme.dart';
import '../utils/logger.dart';
import '../utils/route_transitions.dart';
import '../widgets/custom_bottom_navigation.dart';
import 'content_viewer_screen.dart';

class ContentByTypeScreen extends StatefulWidget {
  final CourseModel course;
  final ModuleModel module;
  final String contentType;
  final String displayName;
  final bool isExamOverviewMode;

  const ContentByTypeScreen({
    super.key,
    required this.course,
    required this.module,
    required this.contentType,
    required this.displayName,
    this.isExamOverviewMode = false,
  });

  @override
  State<ContentByTypeScreen> createState() => _ContentByTypeScreenState();
}

class _ContentByTypeScreenState extends State<ContentByTypeScreen> {
  bool _isLoading = true;
  Map<String, List<ContentModel>> _contentByType = {};
  late String _activeContentType;
  String? _errorMessage;
  int _selectedIndex = 0;
  final _updateService = ContentUpdateService();
  String? _currentUserId;

  /// Set of content-item IDs that have unseen updates in this module.
  /// Fetched once on load and refreshed after returning from the viewer.
  Set<String> _unseenItemIds = {};

  @override
  void initState() {
    super.initState();
    _activeContentType = widget.contentType;
    _currentUserId = FirebaseAuth.instance.currentUser?.uid;
    _loadContent();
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
      final allContent = await firestoreService.getModuleContent(
        widget.course.id,
        widget.module.id,
      );

      Logger.i("Loaded ${allContent.length} total content items");

      final grouped = <String, List<ContentModel>>{};
      for (final item in allContent) {
        grouped.putIfAbsent(item.contentType, () => []).add(item);
      }
      grouped.forEach((_, list) => list.sort((a, b) => a.order.compareTo(b.order)));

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
        _contentByType = grouped;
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

  /// Whether this content item should show a New badge.
  bool _hasUpdateBadge(ContentModel content) {
    if (_updateService.isItemSeen(content.id)) return false;
    return _unseenItemIds.contains(content.id);
  }

  List<String> get _tabTypes {
    // Always show Videos / PDFs / Images like the redesign, plus any extra types present
    final base = ['video', 'pdf', 'image'];
    final extras = _contentByType.keys.where((k) => !base.contains(k)).toList();
    if (!base.contains(_activeContentType) && !extras.contains(_activeContentType)) {
      extras.add(_activeContentType);
    }
    return [...base, ...extras];
  }

  static String _labelForType(String type) {
    switch (type.toLowerCase()) {
      case 'video':
        return 'Videos';
      case 'pdf':
        return 'PDFs';
      case 'image':
        return 'Images';
      case 'audio':
        return 'Audio';
      case 'link':
        return 'Links';
      case 'text':
        return 'Docs';
      default:
        return type.toUpperCase();
    }
  }

  static String _formatDuration(double? seconds) {
    if (seconds == null || seconds <= 0) return '';
    final d = Duration(seconds: seconds.round());
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$s' : '$m:$s';
  }

  void _openItem(ContentModel content, int index) {
    final showBadge = _hasUpdateBadge(content);
    _updateService.markItemSeen(content.id);
    if (showBadge) {
      setState(() {});
    }

    AppNavigator.navigateTo(
      context: context,
      page: ContentViewerScreen(
        course: widget.course,
        module: widget.module,
        initialContentIndex: index,
        filteredContentType: _activeContentType,
        singleContentMode: true,
        isExamOverviewMode: widget.isExamOverviewMode,
      ),
    ).then((_) async {
      if (_currentUserId != null) {
        await _updateService
            .persistItemSeen(
              widget.course.id,
              widget.module.id,
              content.id,
              content.contentType,
              _currentUserId!,
            )
            .catchError(
              (e) => Logger.w('Failed to persist item as seen: $e'),
            );
      }
      await _refreshUnseenIds();
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _contentByType[_activeContentType] ?? [];
    final tabs = _tabTypes;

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
                        trail: [widget.course.title, widget.module.title],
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
                            trail: [widget.course.title, widget.module.title],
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
                          trail: [widget.course.title, widget.module.title],
                        ),
                        const SizedBox(height: 22),
                        Text(
                          widget.module.title,
                          style: A4UText.heading(30, letterSpacing: -0.6),
                        ),
                        const SizedBox(height: 22),
                        _SegmentedTabs(
                          types: tabs,
                          activeType: _activeContentType,
                          labelBuilder: _labelForType,
                          onChanged: (t) => setState(() => _activeContentType = t),
                        ),
                        const SizedBox(height: 22),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: Column(
                            key: ValueKey(_activeContentType),
                            children: [
                              if (items.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 48),
                                  child: Text(
                                    'Nothing here yet',
                                    style: A4UText.body(14, color: A4UColors.muted),
                                  ),
                                ),
                              for (var i = 0; i < items.length; i++) ...[
                                if (_activeContentType.toLowerCase() == 'video')
                                  _buildVideoCard(items[i], i)
                                else
                                  _buildFileRow(items[i], i),
                                const SizedBox(height: 12),
                              ],
                            ],
                          ),
                        ),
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

  Widget _buildVideoCard(ContentModel content, int index) {
    final showBadge = _hasUpdateBadge(content);
    final dur = _formatDuration(content.duration);
    final subtitle = dur.isNotEmpty ? 'Video · $dur · tap to play' : 'Video · tap to play';

    return A4UTappable(
      onTap: () => _openItem(content, index),
      radius: 22,
      shadow: A4UShadows.card,
      child: Column(
        children: [
          SizedBox(
            height: 190,
            width: double.infinity,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Positioned.fill(
                  child: Container(color: A4UColors.navyCard),
                ),
                const Positioned(
                  left: -40,
                  top: -40,
                  child: A4UDecorRing(size: 180, filled: true, color: Color(0x2412B3A0)),
                ),
                Container(
                  width: 64,
                  height: 64,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: Color(0x40000000), blurRadius: 24, offset: Offset(0, 10)),
                    ],
                  ),
                  child: const Icon(Icons.play_arrow_rounded, size: 32, color: A4UColors.navy),
                ),
                if (content.isOneTimeView || showBadge)
                  Positioned(
                    left: 14,
                    top: 14,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (content.isOneTimeView)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: A4UColors.redSoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.lock_rounded, size: 11, color: A4UColors.redInk),
                                const SizedBox(width: 4),
                                Text(
                                  '1× VIEW',
                                  style: A4UText.body(11,
                                      color: A4UColors.redInk,
                                      weight: FontWeight.w700,
                                      letterSpacing: 0.4),
                                ),
                              ],
                            ),
                          ),
                        if (content.isOneTimeView && showBadge) const SizedBox(width: 6),
                        if (showBadge)
                          const A4UPill(
                            'New',
                            background: A4UColors.teal,
                            foreground: A4UColors.tealInk,
                            fontSize: 11,
                            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                A4UIconTile(
                  size: 36,
                  radius: 12,
                  background: A4UColors.tealSoft,
                  child: Text(
                    (index + 1).toString().padLeft(2, '0'),
                    style: A4UText.heading(14,
                        weight: FontWeight.w800, color: A4UColors.tealText),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        content.title,
                        style: A4UText.body(15, weight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: A4UText.body(13, color: A4UColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFileRow(ContentModel content, int index) {
    final showBadge = _hasUpdateBadge(content);
    final type = content.contentType.toLowerCase();
    final (IconData icon, Color bg, Color fg, String defaultSub) = switch (type) {
      'pdf' => (Icons.description_outlined, A4UColors.pdfSoft, A4UColors.pdfInk, 'PDF · tap to open'),
      'image' => (Icons.image_outlined, A4UColors.blueSoft, A4UColors.blueInk, 'Image · tap to view'),
      'audio' => (Icons.headphones_outlined, A4UColors.tealSoft, A4UColors.tealText, 'Audio · tap to listen'),
      'link' => (Icons.link_rounded, A4UColors.amberSoft, A4UColors.amberInk, 'Link · tap to open'),
      _ => (Icons.article_outlined, A4UColors.blueSoft, A4UColors.blueInk, 'Document · tap to read'),
    };

    return A4UTappable(
      onTap: () => _openItem(content, index),
      shadow: A4UShadows.card,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          A4UIconTile(
            icon: icon,
            size: 48,
            radius: 15,
            iconSize: 22,
            background: bg,
            foreground: fg,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  content.title,
                  style: A4UText.body(15, weight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  defaultSub,
                  style: A4UText.body(13, color: A4UColors.muted),
                ),
              ],
            ),
          ),
          if (content.isOneTimeView) ...[
            const SizedBox(width: 6),
            const A4UPill(
              '1×',
              background: A4UColors.redSoft,
              foreground: A4UColors.redInk,
              fontSize: 11,
              padding: EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            ),
          ],
          if (showBadge) ...[
            const SizedBox(width: 6),
            const A4UPill(
              'New',
              fontSize: 11,
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            ),
          ],
          const SizedBox(width: 4),
          const Icon(Icons.chevron_right_rounded, color: A4UColors.faint),
        ],
      ),
    );
  }
}

class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({
    required this.types,
    required this.activeType,
    required this.labelBuilder,
    required this.onChanged,
  });

  final List<String> types;
  final String activeType;
  final String Function(String) labelBuilder;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: A4UColors.chip,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (final t in types)
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(t),
                child: Semantics(
                  selected: t == activeType,
                  button: true,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t == activeType ? Colors.white : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: t == activeType
                          ? const [
                              BoxShadow(
                                color: Color(0x140B1530),
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      labelBuilder(t),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: A4UText.body(
                        14,
                        color: t == activeType ? A4UColors.navy : A4UColors.muted,
                        weight: t == activeType ? FontWeight.w600 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
