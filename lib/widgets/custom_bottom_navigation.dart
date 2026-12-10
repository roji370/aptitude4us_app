import 'package:flutter/material.dart';
import '../ui/a4u_theme.dart';
import '../utils/tab_notifier.dart';

/// Bottom navigation bar matching the Stitch "Aptitude 4 Us" design system.
///
/// Uses a frosted surface with a subtle top border and secondary (teal)
/// highlight for the active tab, matching screen 5 (Home Dashboard).
class CustomBottomNavigation extends StatelessWidget {
  final int selectedIndex;
  final Function(int) onTap;

  const CustomBottomNavigation({
    super.key,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return A4UFloatingNavBar(currentIndex: selectedIndex, onTap: onTap);
  }

  /// Navigate back to MainScreen with the selected tab index.
  ///
  /// Instead of destroying and recreating MainScreen (pushAndRemoveUntil),
  /// this sets the tab via [activeTabNotifier] and pops back to the root
  /// route. MainScreen listens to the notifier and switches tabs without
  /// re-running initState on any of the IndexedStack children.
  static void handleNavigation(BuildContext context, int index) {
    activeTabNotifier.value = index;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }
}