import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'local_ai_interview_screen.dart';
import 'tools_screen.dart';
import 'knowledge_screen.dart';
import 'bookmarks_screen.dart';
import 'settings_screen.dart';
import '../widgets/adaptive_home_navigation.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    @visibleForTesting this.testScreens,
    @visibleForTesting this.testScreenBuilder,
  });

  /// Optional page fixtures for root-shell widget tests; production keeps the
  /// real feature pages below and never supplies this override.
  @visibleForTesting
  final List<Widget>? testScreens;

  /// Builds root-tab fixtures with the production active-tab signal.
  @visibleForTesting
  final List<Widget> Function(bool assistantActive)? testScreenBuilder;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  List<Widget> _buildScreens() => [
        LocalAiInterviewScreen(isActive: _currentIndex == 0),
        const ToolsScreen(),
        const KnowledgeScreen(resizeToAvoidBottomInset: false),
        const BookmarksScreen(),
        const SettingsScreen(resizeToAvoidBottomInset: false),
      ];

  @override
  Widget build(BuildContext context) {
    return AdaptiveHomeNavigation(
      currentIndex: _currentIndex,
      onDestinationSelected: (index) {
        setState(() => _currentIndex = index);
      },
      screens: widget.testScreenBuilder?.call(_currentIndex == 0) ??
          widget.testScreens ??
          _buildScreens(),
      destinations: const [
          AppNavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat),
            label: 'AI',
          ),
          AppNavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: '工具',
          ),
          AppNavigationDestination(
            icon: Icon(Icons.menu_book_outlined),
            selectedIcon: Icon(Icons.menu_book),
            label: '知识',
          ),
          AppNavigationDestination(
            icon: Icon(Icons.bookmark_border),
            selectedIcon: Icon(Icons.bookmark),
            label: '收藏',
          ),
          AppNavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '设置',
          ),
      ],
    );
  }
}