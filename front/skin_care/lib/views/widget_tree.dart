// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/notifiers.dart';
import '../modules/app_config.dart';
import 'pages/chat_page.dart';
import 'pages/history_page.dart';
import 'pages/home_page.dart';
import 'pages/onboarding_page.dart';
import 'pages/profile_page.dart';
import 'pages/scan_page.dart';

class WidgetTree extends StatefulWidget {
  final bool needsOnboarding;

  const WidgetTree({super.key, required this.needsOnboarding});

  @override
  State<WidgetTree> createState() => _WidgetTreeState();
}

class _WidgetTreeState extends State<WidgetTree> {
  late bool _needsOnboarding;

  @override
  void initState() {
    super.initState();
    _needsOnboarding = widget.needsOnboarding;
  }

  Future<void> _acceptDisclaimer() async {
    await AppConfig.setDisclaimerAccepted(true);
    if (!mounted) return;
    setState(() => _needsOnboarding = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_needsOnboarding) {
      return OnboardingPage(onAccepted: _acceptDisclaimer);
    }

    return ValueListenableBuilder<int>(
      valueListenable: selectedTab,
      builder: (context, index, _) {
        return Scaffold(
          body: IndexedStack(
            index: index,
            children: const [
              HomePage(),
              ScanPage(),
              HistoryPage(),
              ChatPage(),
              ProfilePage(),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: index,
            onDestinationSelected: (value) => selectedTab.value = value,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.center_focus_strong_outlined),
                selectedIcon: Icon(Icons.center_focus_strong),
                label: 'Scan',
              ),
              NavigationDestination(
                icon: Icon(Icons.calendar_month_outlined),
                selectedIcon: Icon(Icons.calendar_month_rounded),
                label: 'History',
              ),
              NavigationDestination(
                icon: Icon(Icons.forum_outlined),
                selectedIcon: Icon(Icons.forum),
                label: 'Chat',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profile',
              ),
            ],
          ),
        );
      },
    );
  }
}
