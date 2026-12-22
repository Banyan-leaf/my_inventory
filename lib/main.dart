/// 模块：app / main
/// 职责：应用入口 + 主页壳（底部导航）。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/bootstrap.dart';
import 'app/pages/dashboard/dashboard_page.dart';
import 'app/pages/items_page.dart';
import 'app/pages/location_page.dart';
import 'app/pages/settings_page.dart';
import 'app/pages/suggest_page.dart';
import 'app/widgets/tutorial_overlay.dart';
import 'core/database/database_factory_setup.dart';
import 'core/theme/skin_manager.dart';
import 'core/theme/theme_manager.dart';
import 'core/tutorial/tutorial_controller.dart';
import 'core/tutorial/tutorial_models.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 手机端可能切到远程数据库，必须先等它决定好 factory 再打开数据库。
  await setupDatabaseFactory();
  await ThemeManager.instance.load();
  await SkinManager.instance.load();
  await bootstrap();
  // 首次启动直接进入“亲手做一遍”的物品页课程；只自动出现一次。
  final startInteractiveTutorial = await TutorialProgress.claimFirstRun();
  runApp(
    ProviderScope(child: MyApp(autoStartTutorial: startInteractiveTutorial)),
  );
}

class MyApp extends StatelessWidget {
  final bool autoStartTutorial;

  const MyApp({super.key, this.autoStartTutorial = false});

  @override
  Widget build(BuildContext context) {
    // 外观优先：ThemeManager 决定亮度，SkinManager 决定色相
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeManager.instance,
      builder: (_, mode, _) {
        return ValueListenableBuilder<Skin>(
          valueListenable: SkinManager.instance,
          builder: (_, skin, _) {
            return MaterialApp(
              title: '物品管理',
              theme: ThemeData(
                useMaterial3: true,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: skin.seedColor,
                  brightness: Brightness.light,
                ),
              ),
              darkTheme: ThemeData(
                useMaterial3: true,
                colorScheme: ColorScheme.fromSeed(
                  seedColor: skin.seedColor,
                  brightness: Brightness.dark,
                ),
              ),
              themeMode: mode,
              builder: (context, child) =>
                  TutorialOverlayHost(child: child ?? const SizedBox.shrink()),
              home: HomeShell(autoStartTutorial: autoStartTutorial),
            );
          },
        );
      },
    );
  }
}

class HomeShell extends StatefulWidget {
  final bool autoStartTutorial;

  const HomeShell({super.key, this.autoStartTutorial = false});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  int? _lastTutorialTab;

  @override
  void initState() {
    super.initState();
    TutorialController.instance.addListener(_onTutorialChanged);
    if (widget.autoStartTutorial) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          TutorialController.instance.start(TutorialTrackId.items);
        }
      });
    }
  }

  @override
  void dispose() {
    TutorialController.instance.removeListener(_onTutorialChanged);
    super.dispose();
  }

  void _onTutorialChanged() {
    if (!mounted) return;
    final requested = TutorialController.instance.requestedTab;
    if (requested == null) {
      _lastTutorialTab = null;
      return;
    }
    if (requested != _lastTutorialTab && requested != _index) {
      _lastTutorialTab = requested;
      setState(() => _index = requested);
    } else {
      _lastTutorialTab = requested;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          ItemsPage(),
          LocationPage(),
          SuggestPage(),
          DashboardPage(),
          SettingsPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2),
            label: '物品',
          ),
          NavigationDestination(
            icon: Icon(Icons.place_outlined),
            selectedIcon: Icon(Icons.place),
            label: '位置',
          ),
          NavigationDestination(
            icon: Icon(Icons.search_outlined),
            selectedIcon: Icon(Icons.search),
            label: '联想',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart),
            label: '统计',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: '设置',
          ),
        ],
      ),
    );
  }
}
