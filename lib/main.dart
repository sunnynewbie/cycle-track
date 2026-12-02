import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:liquid_glass_renderer/liquid_glass_renderer.dart';

import 'data/repositories/ride_repository_impl.dart';
import 'domain/repositories/ride_repository.dart';
import 'presentation/bloc/history/history_bloc.dart';
import 'presentation/bloc/history/history_event.dart';
import 'presentation/bloc/ride/ride_bloc.dart';
import 'presentation/bloc/ride/ride_event.dart';
import 'presentation/bloc/ride/ride_state.dart';
import 'presentation/screens/history_screen.dart';
import 'presentation/screens/live_ride_screen.dart';
import 'presentation/screens/settings_screen.dart';
import 'presentation/widgets/glass_surface.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidGlass.precache();
  runApp(CycleTrackApp(repository: RideRepositoryImpl()));
}

class CycleTrackApp extends StatefulWidget {
  CycleTrackApp({super.key, RideRepository? repository})
      : _repository = repository ?? RideRepositoryImpl();

  final RideRepository _repository;

  @override
  State<CycleTrackApp> createState() => _CycleTrackAppState();
}

class _CycleTrackAppState extends State<CycleTrackApp> {
  int _selectedTab = 0;

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider<RideRepository>.value(
      value: widget._repository,
      child: MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) => RideBloc(repository: widget._repository)
              ..add(const RideInitialized()),
          ),
          BlocProvider(
            create: (_) => HistoryBloc(repository: widget._repository)
              ..add(const HistoryLoaded()),
          ),
        ],
        child: MultiBlocListener(
          listeners: [
            BlocListener<RideBloc, RideState>(
              listenWhen: (prev, curr) =>
                  prev.lastSavedRide != curr.lastSavedRide && curr.lastSavedRide != null,
              listener: (context, _) {
                context.read<HistoryBloc>().add(const HistoryLoaded());
              },
            ),
            BlocListener<RideBloc, RideState>(
              listenWhen: (prev, curr) => prev.isFullScreen != curr.isFullScreen,
              listener: (context, state) {
                SystemChrome.setEnabledSystemUIMode(
                  state.isFullScreen
                      ? SystemUiMode.immersiveSticky
                      : SystemUiMode.edgeToEdge,
                );
              },
            ),
          ],
          child: CupertinoApp(
            title: 'Cycle Track',
            debugShowCheckedModeBanner: false,
            theme: const CupertinoThemeData(
              primaryColor: CupertinoColors.systemBlue,
            ),
            home: BackdropGroup(
              child: Stack(
                children: [
                  IndexedStack(
                    index: _selectedTab,
                    children: [
                      CupertinoTabView(builder: (_) => const LiveRideScreen()),
                      CupertinoTabView(
                        builder: (_) => HistoryScreen(
                          onReturnToRide: () => setState(() => _selectedTab = 0),
                        ),
                      ),
                      CupertinoTabView(builder: (_) => const SettingsScreen()),
                    ],
                  ),
                  BlocSelector<RideBloc, RideState, bool>(
                    selector: (state) => state.isFullScreen,
                    builder: (context, isFullScreen) {
                      if (isFullScreen && _selectedTab == 0) {
                        return const SizedBox.shrink();
                      }
                      final brightness = CupertinoTheme.brightnessOf(context);
                      return Positioned(
                        left: 24,
                        right: 24,
                        bottom: 16,
                        child: SafeArea(
                          top: false,
                          child: LiquidGlassLayer(
                            useBackdropGroup: true,
                            settings: LiquidGlassSettings.ios27Regular(
                              brightness: brightness,
                            ),
                            child: _FloatingGlassTabBar(
                              selectedIndex: _selectedTab,
                              onSelect: (index) => setState(() => _selectedTab = index),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FloatingGlassTabBar extends StatelessWidget {
  const _FloatingGlassTabBar({
    required this.selectedIndex,
    required this.onSelect,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      borderRadius: 999,
      interactive: true,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: _TabPillItem(
              icon: CupertinoIcons.speedometer,
              label: 'Ride',
              selected: selectedIndex == 0,
              onTap: () => onSelect(0),
            ),
          ),
          Expanded(
            child: _TabPillItem(
              icon: CupertinoIcons.clock,
              label: 'History',
              selected: selectedIndex == 1,
              onTap: () => onSelect(1),
            ),
          ),
          Expanded(
            child: _TabPillItem(
              icon: CupertinoIcons.gear,
              label: 'Settings',
              selected: selectedIndex == 2,
              onTap: () => onSelect(2),
            ),
          ),
        ],
      ),
    );
  }
}

class _TabPillItem extends StatelessWidget {
  const _TabPillItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final activeColor = CupertinoColors.systemBlue.resolveFrom(context);
    final inactiveColor = CupertinoColors.secondaryLabel.resolveFrom(context);

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected
                ? activeColor.withValues(alpha: 0.16)
                : CupertinoColors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 20,
                  color: selected ? activeColor : inactiveColor,
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? activeColor : inactiveColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
