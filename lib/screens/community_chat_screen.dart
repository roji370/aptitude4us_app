import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/community_chat_message.dart';
import '../services/community_chat_service.dart';
import '../services/attachment_service.dart';
import '../services/auth_service.dart';
import '../services/auth_persistence_service.dart';
import '../utils/app_colors.dart';
import '../utils/community_merge.dart';
import '../widgets/community_chat_message_bubble.dart';
import '../widgets/new_message_entrance.dart';
import '../widgets/attachment_picker.dart';
import '../widgets/protected_course_content.dart';
import '../widgets/reply_input_widget.dart';
import '../utils/responsive_helper.dart';
import '../utils/logger.dart';

class CommunityChatScreen extends StatefulWidget {
  const CommunityChatScreen({super.key});

  @override
  State<CommunityChatScreen> createState() => _CommunityChatScreenState();
}

class _CommunityChatScreenState extends State<CommunityChatScreen>
    with TickerProviderStateMixin {
  final CommunityChatService _chatService = CommunityChatService();
  final AuthService _authService = AuthService();
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _inputFocusNode = FocusNode();

  // ── Core message state ──
  List<CommunityChatMessage> _messages = [];
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _hasMoreMessages = true;
  String? _error;
  final int _messagesPerBatch = 30;

  // ── Live subscription ──
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  // ── Scroll-safe incoming messages ──
  // While the user is scrolled up (offset ≥ 100), new incoming messages are
  // held here instead of being inserted into _messages.
  List<CommunityChatMessage> _pendingIncoming = [];
  // When a no-overlap replace is detected while scrolled up, the fetched page
  // is stored here and applied on pill tap or scroll-to-bottom.
  List<CommunityChatMessage>? _pendingReplace;

  // ── Entrance animation tracking ──
  // Only ids in this set get wrapped with NewMessageEntrance(animate: true).
  final Set<String> _entering = {};

  // ── Reply functionality ──
  CommunityChatMessage? _replyingToMessage;
  bool _isSendingReply = false;

  // ── Reply preview resolution cache ──
  final Map<String, CommunityChatMessage> _repliedMessageCache = {};
  final Set<String> _replyFetchInFlight = {};

  // ── Display name resolved once ──
  String _displayName = 'Student';

  // ── Message highlighting ──
  String? _highlightedMessageId;
  late AnimationController _highlightAnimationController;
  late Animation<double> _highlightAnimation;

  // ── Scroll-to-message ──
  bool _isScrollingToMessage = false;

  // ── Send state ──
  bool _isSending = false;

  // ── UI animation controllers ──
  late AnimationController _inputAnimationController;
  late AnimationController _fabAnimationController;
  late AnimationController _refreshAnimationController;
  late Animation<double> _refreshRotationAnimation;

  bool _isRefreshing = false;

  @override
  void initState() {
    super.initState();
    _initializeAnimations();
    _setupInputListener();
    _resolveDisplayName();
    _loadFromCacheAndSubscribe();
    _setupScrollListener();
    _chatService.addWelcomeMessageIfNeeded();
  }

  // ── Initialization ──

  void _initializeAnimations() {
    _highlightAnimationController = AnimationController(
      duration: const Duration(milliseconds: 2000),
      vsync: this,
    );
    _highlightAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _highlightAnimationController,
        curve: Curves.easeInOut,
      ),
    );

    _inputAnimationController = AnimationController(
      duration: const Duration(milliseconds: 200),
      vsync: this,
    );

    _fabAnimationController = AnimationController(
      duration: const Duration(milliseconds: 150),
      vsync: this,
    );

    _refreshAnimationController = AnimationController(
      duration: const Duration(milliseconds: 800),
      vsync: this,
    );

    _refreshRotationAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _refreshAnimationController,
        curve: Curves.easeInOut,
      ),
    );
  }

  void _setupInputListener() {
    _inputFocusNode.addListener(() {
      if (_inputFocusNode.hasFocus) {
        _inputAnimationController.forward();
      } else {
        _inputAnimationController.reverse();
      }
    });
  }

  void _resolveDisplayName() async {
    try {
      final cachedUser = await AuthPersistenceService.getUserData();
      if (cachedUser != null && cachedUser.displayName.isNotEmpty) {
        _displayName = cachedUser.displayName;
        return;
      }
      final userData = await _authService.getUserData();
      if (userData != null && userData.displayName.isNotEmpty) {
        _displayName = userData.displayName;
        return;
      }
      final user = FirebaseAuth.instance.currentUser;
      if (user?.displayName != null && user!.displayName!.isNotEmpty) {
        _displayName = user.displayName!;
      }
    } catch (e) {
      Logger.e('Error getting user display name: $e');
    }
  }

  void _loadFromCacheAndSubscribe() {
    // Step 1: Show cached messages instantly (no skeleton).
    final cached = CommunityChatService.cachedMessages;
    if (cached.isNotEmpty) {
      _messages = cached;
      _isLoading = false;
    }

    // Step 2: Subscribe to live snapshot.
    _subscribe();
  }

  void _subscribe() {
    _subscription?.cancel();
    _subscription = _chatService
        .getCommunityMessagesStream(limit: _messagesPerBatch)
        .listen(
      _onSnapshot,
      onError: (e) {
        if (!mounted) return;
        Logger.e('Community chat stream error: $e');
        if (_messages.isEmpty) {
          setState(() {
            _error = 'Error loading messages: $e';
            _isLoading = false;
          });
        }
      },
    );
  }

  // ── Snapshot handler (synchronous, no awaits) ──

  void _onSnapshot(QuerySnapshot<Map<String, dynamic>> querySnapshot) {
    if (!mounted) return;

    final snapshot = querySnapshot.docs
        .map((doc) => CommunityChatMessage.fromFirestore(doc))
        .toList();

    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    // Also-known: ids sitting in _pendingIncoming so we don't double-queue.
    final alsoKnown = _pendingIncoming.map((m) => m.id).toSet();

    final result = mergeCommunitySnapshot(
      existing: _messages,
      snapshot: snapshot,
      alsoKnown: alsoKnown,
      currentUid: currentUid,
    );

    if (!result.changed && !_isLoading) return;

    // Determine if we're scrolled up.
    final isScrolledUp = _scrollController.hasClients &&
        _scrollController.offset >= 100;

    if (result.wasReplaced && isScrolledUp) {
      // Don't apply the replace while scrolled up — store it.
      _pendingReplace = snapshot;
      setState(() {
        _isLoading = false;
        _error = null;
      });
      return;
    }

    if (result.newIncomingIds.isNotEmpty && isScrolledUp) {
      // Hold new incoming messages in _pendingIncoming instead of inserting.
      for (final msg in result.messages) {
        if (result.newIncomingIds.contains(msg.id)) {
          if (!_pendingIncoming.any((m) => m.id == msg.id)) {
            _pendingIncoming.add(msg);
          }
        }
      }
      // Apply the merge result WITHOUT the new incoming messages.
      final filtered = result.messages
          .where((m) => !result.newIncomingIds.contains(m.id))
          .toList();
      setState(() {
        _messages = filtered;
        _isLoading = false;
        _error = null;
      });
      CommunityChatService.updateCache(filtered);
      return;
    }

    // At bottom or no new incoming — apply everything.
    // Mark new messages for entrance animation.
    for (final id in result.newIncomingIds) {
      _entering.add(id);
    }
    for (final id in result.newOwnIds) {
      _entering.add(id);
    }

    setState(() {
      _messages = result.messages;
      _isLoading = false;
      _error = null;
      if (result.wasReplaced) {
        _hasMoreMessages = snapshot.length >= _messagesPerBatch;
      }
    });

    CommunityChatService.updateCache(result.messages);

    // Auto-scroll to bottom for new messages.
    if ((result.newIncomingIds.isNotEmpty || result.newOwnIds.isNotEmpty) &&
        _scrollController.hasClients &&
        _scrollController.offset < 100) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  // ── Scroll listener ──

  void _setupScrollListener() {
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!mounted || !_scrollController.hasClients) return;

    final offset = _scrollController.offset;
    final maxExtent = _scrollController.position.maxScrollExtent;

    // Pagination: load older messages when near the top.
    if (offset >= maxExtent - 200 &&
        !_isLoadingMore &&
        _hasMoreMessages) {
      _loadOlderMessages();
    }

    // Merge pending incoming when user scrolls back to bottom.
    if (offset < 100) {
      if (_pendingReplace != null) {
        _applyPendingReplace();
      } else if (_pendingIncoming.isNotEmpty) {
        _mergePendingIncoming();
      }
    }
  }

  // ── Pending message management ──

  void _mergePendingIncoming() {
    if (!mounted || _pendingIncoming.isEmpty) return;

    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    for (final msg in _pendingIncoming) {
      _entering.add(msg.id);
    }

    final merged = mergeCommunitySnapshot(
      existing: _messages,
      snapshot: _pendingIncoming,
      currentUid: currentUid,
    );

    setState(() {
      _messages = merged.messages;
      _pendingIncoming = [];
    });

    CommunityChatService.updateCache(merged.messages);

    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  void _applyPendingReplace() {
    if (!mounted) return;
    final fetched = _pendingReplace;
    if (fetched == null) return;

    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    final result = mergeCommunitySnapshot(
      existing: _messages,
      snapshot: fetched,
      currentUid: currentUid,
    );

    setState(() {
      _messages = result.messages;
      _hasMoreMessages = fetched.length >= _messagesPerBatch;
      _pendingReplace = null;
      _pendingIncoming = [];
    });

    CommunityChatService.updateCache(result.messages);

    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  int get _pendingCount => _pendingIncoming.length;
  bool get _hasPending =>
      _pendingIncoming.isNotEmpty || _pendingReplace != null;

  String get _pendingPillLabel {
    if (_pendingReplace != null) return 'New messages';
    final count = _pendingCount;
    return count == 1 ? '1 new message' : '$count new messages';
  }

  void _onPendingPillTapped() {
    if (_pendingReplace != null) {
      _applyPendingReplace();
    } else {
      _mergePendingIncoming();
    }
  }

  // ── Pagination ──

  Future<void> _loadOlderMessages() async {
    if (_isLoadingMore || !_hasMoreMessages) return;

    // Find the oldest non-pending message for the cursor.
    CommunityChatMessage? oldest;
    for (var i = _messages.length - 1; i >= 0; i--) {
      if (!_messages[i].isPending) {
        oldest = _messages[i];
        break;
      }
    }
    if (oldest == null) return;

    setState(() => _isLoadingMore = true);

    try {
      final older = await _chatService.getOlderMessages(
        beforeTimestamp: oldest.timestamp,
        beforeId: oldest.id,
        limit: _messagesPerBatch,
      );

      if (!mounted) return;

      setState(() {
        if (older.isNotEmpty) {
          // Deduplicate before adding.
          final existingIds = _messages.map((m) => m.id).toSet();
          final newOlder = older.where((m) => !existingIds.contains(m.id));
          _messages = [..._messages, ...newOlder];
        }
        _hasMoreMessages = older.length >= _messagesPerBatch;
        _isLoadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingMore = false);
      Logger.e('Error loading older community messages: $e');
      if (mounted) {
        _showSnackBar('Error loading more messages', isError: true);
      }
    }
  }

  // ── Send message (non-blocking for text) ──

  Future<void> _sendMessage() async {
    if (_messageController.text.trim().isEmpty ||
        _isSending ||
        _isSendingReply) {
      return;
    }

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    // Haptic feedback
    HapticFeedback.lightImpact();

    // Animation feedback
    _fabAnimationController.forward().then((_) {
      _fabAnimationController.reverse();
    });

    final messageText = _messageController.text.trim();

    // Clear input immediately for responsiveness.
    _messageController.clear();

    // Clear reply state immediately.
    final replyToId = _replyingToMessage?.id;
    if (_replyingToMessage != null) {
      setState(() {
        _replyingToMessage = null;
        _isSendingReply = false;
      });
    }

    // Fire-and-forget: sendMessage now doesn't await, so the local write
    // appears instantly in the Firestore snapshot with hasPendingWrites=true.
    // No _isSending gate for text sends — the user can send another message
    // immediately.
    try {
      _chatService.sendMessage(
        senderId: user.uid,
        senderName: _displayName,
        text: messageText,
        replyToMessageId: replyToId,
      );

      // Success feedback
      HapticFeedback.selectionClick();

      // Scroll to bottom to see the new message.
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    } catch (e) {
      if (mounted) {
        _showSnackBar(
          'Failed to send message: ${e.toString()}',
          isError: true,
        );
        // Restore message text on error.
        _messageController.text = messageText;
      }
    }
  }

  // ── Reply functionality ──

  void _startReply(CommunityChatMessage message) {
    setState(() {
      _replyingToMessage = message;
    });
    _inputFocusNode.requestFocus();
  }

  void _cancelReply() {
    setState(() {
      _replyingToMessage = null;
    });
  }

  // ── Scroll to message ──

  Future<void> _scrollToMessage(String messageId) async {
    Logger.i(
      'Community Chat - Scroll-to-message requested for ID: $messageId',
    );

    if (_isScrollingToMessage || messageId.isEmpty) return;

    setState(() => _isScrollingToMessage = true);

    try {
      // Search _messages first.
      var messageIndex = _messages.indexWhere((msg) => msg.id == messageId);

      // If not found, try loading older pages (up to 5).
      if (messageIndex == -1) {
        for (var attempt = 0;
            attempt < 5 && messageIndex == -1 && _hasMoreMessages;
            attempt++) {
          await _loadOlderMessages();
          messageIndex = _messages.indexWhere((msg) => msg.id == messageId);
        }
      }

      if (messageIndex == -1) {
        _showSnackBar('Message not found', isError: true);
        return;
      }

      // Calculate scroll position.
      final itemHeight = _estimateMessageHeight();
      final targetScrollOffset = messageIndex * itemHeight;

      if (_scrollController.hasClients) {
        final maxScrollExtent = _scrollController.position.maxScrollExtent;
        final clampedOffset = targetScrollOffset.clamp(0.0, maxScrollExtent);

        await _scrollController.animateTo(
          clampedOffset,
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeInOutCubic,
        );
      }

      await _highlightMessage(messageId);
    } catch (e) {
      Logger.e('Error scrolling to message: $e');
      _showSnackBar('Could not find the message', isError: true);
    } finally {
      if (mounted) {
        setState(() => _isScrollingToMessage = false);
      }
    }
  }

  double _estimateMessageHeight() {
    return ResponsiveHelper.getAdaptiveSpacing(
      context,
      compact: 80.0,
      regular: 90.0,
      pro: 100.0,
      large: 110.0,
      extraLarge: 120.0,
    );
  }

  Future<void> _highlightMessage(String messageId) async {
    if (!mounted) return;
    setState(() => _highlightedMessageId = messageId);
    await _highlightAnimationController.forward();
    await Future.delayed(const Duration(milliseconds: 1500));
    await _highlightAnimationController.reverse();
    if (mounted) {
      setState(() => _highlightedMessageId = null);
    }
  }

  // ── Reply preview resolution ──

  CommunityChatMessage? _resolveReply(CommunityChatMessage message) {
    if (message.replyToMessage != null) return message.replyToMessage;
    final replyToId = message.replyToMessageId;
    if (replyToId == null) return null;

    // Check loaded messages first.
    for (final m in _messages) {
      if (m.id == replyToId) return m;
    }

    // Check the cache.
    if (_repliedMessageCache.containsKey(replyToId)) {
      return _repliedMessageCache[replyToId];
    }

    // Fetch it (once) in the background.
    if (!_replyFetchInFlight.contains(replyToId)) {
      _replyFetchInFlight.add(replyToId);
      _chatService.getMessageById(replyToId).then((fetched) {
        if (fetched != null && mounted) {
          _repliedMessageCache[replyToId] = fetched;
          setState(() {
            // Just trigger a rebuild — the cache now has the message.
          });
        }
        _replyFetchInFlight.remove(replyToId);
      });
    }

    return null;
  }

  // ── Refresh ──

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;

    HapticFeedback.lightImpact();

    setState(() => _isRefreshing = true);
    _refreshAnimationController.repeat();

    try {
      await _chatService.addWelcomeMessageIfNeeded();
    } catch (e) {
      Logger.e('Error during refresh: $e');
      if (mounted) {
        _showSnackBar('Refresh failed. Please try again.', isError: true);
      }
    } finally {
      if (mounted) {
        await _refreshAnimationController.animateTo(
          1.0,
          duration: const Duration(milliseconds: 200),
        );
        _refreshAnimationController.stop();
        _refreshAnimationController.reset();

        // Cancel and re-subscribe to get a fresh snapshot.
        _subscribe();

        setState(() {
          _isRefreshing = false;
        });

        HapticFeedback.selectionClick();
      }
    }
  }

  // ── Attachment send ──

  Future<void> _sendAttachment(AttachmentData attachment) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    setState(() => _isSending = true);

    try {
      await _chatService.sendMessageWithAttachment(
        senderId: user.uid,
        senderName: _displayName,
        attachment: attachment,
        text: _messageController.text.trim().isEmpty
            ? null
            : _messageController.text.trim(),
      );

      _messageController.clear();
      HapticFeedback.selectionClick();
    } catch (e) {
      if (mounted) {
        _showSnackBar(
          'Failed to send attachment: ${e.toString()}',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  void _showAttachmentPicker(BuildContext context) {
    showAttachmentPicker(
      context,
      onAttachmentSelected: (AttachmentData attachment) {
        _sendAttachment(attachment);
      },
      onError: (String error) {
        _showSnackBar(error, isError: true);
      },
    );
  }

  // ── Snackbar ──

  void _showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: ResponsiveHelper.getAdaptiveBorderRadius(
            context,
            compact: 8.0,
            regular: 10.0,
            pro: 12.0,
            large: 12.0,
            extraLarge: 14.0,
          ),
        ),
        margin: ResponsiveHelper.getScreenHorizontalPadding(context),
      ),
    );
  }

  // ── Dispose ──

  @override
  void dispose() {
    _subscription?.cancel();
    _messageController.dispose();
    _scrollController.dispose();
    _inputFocusNode.dispose();
    _inputAnimationController.dispose();
    _fabAnimationController.dispose();
    _highlightAnimationController.dispose();
    _refreshAnimationController.dispose();
    super.dispose();
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: _buildAppBar(theme),
      body: ProtectedCourseContent(
        contentTitle: 'Community Chat',
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: Container(
                  color: Colors.grey[100],
                  child: _buildBody(),
                ),
              ),
              _buildMessageInput(theme),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0.5,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: Colors.black),
        onPressed: () => Navigator.pop(context),
      ),
      title: const Text(
        'Community Chat',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: Colors.black,
        ),
      ),
      actions: [
        AnimatedBuilder(
          animation: _refreshRotationAnimation,
          builder: (context, child) {
            return IconButton(
              icon: RotationTransition(
                turns: _refreshRotationAnimation,
                child: Icon(
                  Icons.refresh,
                  color: _isRefreshing ? Colors.grey[400] : Colors.black,
                ),
              ),
              onPressed: _isRefreshing ? null : _handleRefresh,
              tooltip: 'Refresh',
            );
          },
        ),
      ],
    );
  }

  Widget _buildBody() {
    if (_isLoading && _messages.isEmpty) {
      return _buildLoadingState();
    }

    if (_error != null && _messages.isEmpty) {
      return _buildErrorState(_error!);
    }

    if (_messages.isEmpty) {
      return _buildEmptyState();
    }

    return _buildMessagesList();
  }

  Widget _buildMessagesList() {
    final currentUser = FirebaseAuth.instance.currentUser;

    return Stack(
      children: [
        ListView.builder(
          controller: _scrollController,
          reverse: true,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          // ignore: deprecated_member_use
          cacheExtent: 500,
          itemCount: _messages.length + (_isLoadingMore ? 1 : 0),
          padding: EdgeInsets.only(
            top: ResponsiveHelper.getAdaptiveSpacing(
              context,
              compact: 8.0,
              regular: 12.0,
              pro: 16.0,
              large: 20.0,
              extraLarge: 24.0,
            ),
            bottom: ResponsiveHelper.getAdaptiveSpacing(
              context,
              compact: 8.0,
              regular: 12.0,
              pro: 16.0,
              large: 20.0,
              extraLarge: 24.0,
            ),
          ),
          itemBuilder: (context, index) {
            // Loading more indicator at the top (end of reversed list).
            if (index == _messages.length) {
              return const Padding(
                padding: EdgeInsets.all(16.0),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              );
            }

            final message = _messages[index];
            final isCurrentUser = message.senderId == currentUser?.uid;

            // Resolve reply preview from loaded messages or cache.
            final resolvedReply = _resolveReply(message);
            final displayMessage = resolvedReply != null &&
                    message.replyToMessage == null
                ? message.copyWith(replyToMessage: resolvedReply)
                : message;

            final shouldAnimate = _entering.contains(message.id);

            final bubble = CommunityChatMessageBubble(
              key: ValueKey(message.id),
              message: displayMessage,
              isCurrentUser: isCurrentUser,
              onReply: () => _startReply(message),
              onScrollToMessage: _scrollToMessage,
              isHighlighted: _highlightedMessageId == message.id,
              highlightAnimation: _highlightAnimation,
              animate: false, // Disable built-in bubble animation.
            );

            if (shouldAnimate) {
              return NewMessageEntrance(
                animate: true,
                isMe: isCurrentUser,
                onDone: () => _entering.remove(message.id),
                child: bubble,
              );
            }

            return bubble;
          },
        ),

        // "New messages" pill.
        if (_hasPending)
          Positioned(
            bottom: 16,
            left: 0,
            right: 0,
            child: Center(
              child: GestureDetector(
                onTap: _onPendingPillTapped,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.arrow_downward,
                        color: Colors.white,
                        size: 16,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _pendingPillLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildLoadingState() {
    // Skeleton loader for smoother perceived performance
    return Container(
      color: Colors.grey[100],
      child: ListView.builder(
        padding: EdgeInsets.all(
          ResponsiveHelper.getAdaptiveSpacing(
            context,
            compact: 8.0,
            regular: 12.0,
            pro: 16.0,
            large: 20.0,
            extraLarge: 24.0,
          ),
        ),
        itemCount: 8,
        itemBuilder: (context, index) {
          final isMe = index % 3 == 0;
          return Align(
            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              margin: EdgeInsets.symmetric(
                vertical: ResponsiveHelper.getAdaptiveSpacing(
                  context,
                  compact: 4.0,
                  regular: 6.0,
                  pro: 8.0,
                  large: 10.0,
                  extraLarge: 12.0,
                ),
                horizontal: ResponsiveHelper.getAdaptiveSpacing(
                  context,
                  compact: 8.0,
                  regular: 12.0,
                  pro: 16.0,
                  large: 20.0,
                  extraLarge: 24.0,
                ),
              ),
              child: _buildSkeletonBubble(isMe),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSkeletonBubble(bool isMe) {
    return Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.75,
      ),
      padding: EdgeInsets.all(
        ResponsiveHelper.getAdaptiveSpacing(
          context,
          compact: 12.0,
          regular: 14.0,
          pro: 16.0,
          large: 18.0,
          extraLarge: 20.0,
        ),
      ),
      decoration: BoxDecoration(
        color: isMe ? Colors.blue[50] : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sender name skeleton
          if (!isMe)
            Container(
              width: 80,
              height: 10,
              margin: const EdgeInsets.only(bottom: 6),
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          // Message text skeleton
          Container(
            width: isMe ? 120 : 160,
            height: 12,
            margin: const EdgeInsets.only(bottom: 4),
            decoration: BoxDecoration(
              color: Colors.grey[200],
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Container(
            width: isMe ? 80 : 100,
            height: 12,
            decoration: BoxDecoration(
              color: Colors.grey[200],
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String error) {
    return Center(
      child: Padding(
        padding: ResponsiveHelper.getScreenHorizontalPadding(context),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.error_outline,
              size: ResponsiveHelper.adaptiveFontSize(context, 80.0),
              color: Theme.of(
                context,
              ).colorScheme.error.withValues(alpha: 0.5),
            ),
            SizedBox(
              height: ResponsiveHelper.getAdaptiveSpacing(
                context,
                compact: 16.0,
                regular: 20.0,
                pro: 24.0,
                large: 28.0,
                extraLarge: 32.0,
              ),
            ),
            Text(
              'Unable to load messages',
              style: TextStyle(
                fontSize: ResponsiveHelper.adaptiveFontSize(context, 20.0),
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(
              height: ResponsiveHelper.getAdaptiveSpacing(
                context,
                compact: 8.0,
                regular: 10.0,
                pro: 12.0,
                large: 14.0,
                extraLarge: 16.0,
              ),
            ),
            Text(
              error,
              style: TextStyle(
                fontSize: ResponsiveHelper.adaptiveFontSize(context, 14.0),
                color: Theme.of(context).colorScheme.error,
              ),
              textAlign: TextAlign.center,
            ),
            SizedBox(
              height: ResponsiveHelper.getAdaptiveSpacing(
                context,
                compact: 16.0,
                regular: 20.0,
                pro: 24.0,
                large: 28.0,
                extraLarge: 32.0,
              ),
            ),
            FilledButton.icon(
              onPressed: _isRefreshing ? null : _handleRefresh,
              icon: const Icon(Icons.refresh),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: ResponsiveHelper.getScreenHorizontalPadding(context),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.forum_outlined,
              size: ResponsiveHelper.adaptiveFontSize(context, 80.0),
              color: Theme.of(
                context,
              ).colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            SizedBox(
              height: ResponsiveHelper.getAdaptiveSpacing(
                context,
                compact: 16.0,
                regular: 20.0,
                pro: 24.0,
                large: 28.0,
                extraLarge: 32.0,
              ),
            ),
            Text(
              'Welcome to the Community!',
              style: TextStyle(
                fontSize: ResponsiveHelper.adaptiveFontSize(context, 20.0),
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            SizedBox(
              height: ResponsiveHelper.getAdaptiveSpacing(
                context,
                compact: 8.0,
                regular: 10.0,
                pro: 12.0,
                large: 14.0,
                extraLarge: 16.0,
              ),
            ),
            Text(
              'Be the first to start the conversation.\nShare your thoughts and connect with others!',
              style: TextStyle(
                fontSize: ResponsiveHelper.adaptiveFontSize(context, 14.0),
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageInput(ThemeData theme) {
    return Container(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 8,
        bottom: MediaQuery.of(context).padding.bottom + 8,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Column(
        children: [
          // Reply input widget (if replying)
          if (_replyingToMessage != null)
            ReplyInputWidget(
              quotedMessage: _replyingToMessage,
              onCancelReply: _cancelReply,
              onSendReply: (text) {
                _messageController.text = text;
                _sendMessage();
              },
              textController: _messageController,
              focusNode: _inputFocusNode,
              isSending: _isSendingReply,
            ),

          // Regular message input
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Attachment Button
              GestureDetector(
                onTap: () {
                  _showAttachmentPicker(context);
                },
                child: Container(
                  padding: const EdgeInsets.all(10),
                  child: Icon(
                    Icons.attach_file,
                    color: Colors.grey[600],
                    size: 24,
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Pill-shaped Text Input Field
              Expanded(
                child: Container(
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(100),
                    border: Border.all(color: Colors.grey[300]!, width: 1),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.03),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(100),
                    child: TextField(
                      controller: _messageController,
                      focusNode: _inputFocusNode,
                      decoration: InputDecoration(
                        hintText: 'Type a message',
                        hintStyle: TextStyle(
                          fontSize: 15,
                          color: Colors.grey[400],
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(100),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(100),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(100),
                          borderSide: BorderSide.none,
                        ),
                        errorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(100),
                          borderSide: BorderSide.none,
                        ),
                        focusedErrorBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(100),
                          borderSide: BorderSide.none,
                        ),
                        disabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(100),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                      maxLines: null,
                      textCapitalization: TextCapitalization.sentences,
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Send Button
              GestureDetector(
                onTap: _sendMessage,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  child: _isSending
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              AppColors.secondary,
                            ),
                          ),
                        )
                      : Icon(Icons.send, color: Colors.grey[600], size: 24),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
