import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'data/repositories/ride_repository_impl.dart';
import 'domain/repositories/ride_repository.dart';
import 'presentation/bloc/history/history_bloc.dart';
import 'presentation/bloc/history/history_event.dart';
import 'presentation/bloc/ride/ride_bloc.dart';
import 'presentation/bloc/ride/ride_event.dart';
import 'presentation/bloc/ride/ride_state.dart';
import 'presentation/screens/history_screen.dart';
import 'presentation/screens/live_ride_screen.dart';
import 'presentation/widgets/glass_surface.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
        child: BlocListener<RideBloc, RideState>(
          listenWhen: (prev, curr) =>
              prev.lastSavedRide != curr.lastSavedRide && curr.lastSavedRide != null,
          listener: (context, _) {
            context.read<HistoryBloc>().add(const HistoryLoaded());
          },
          child: CupertinoApp(
            title: 'Cycle Track',
            debugShowCheckedModeBanner: false,
            theme: const CupertinoThemeData(
              primaryColor: CupertinoColors.systemBlue,
            ),
            home: Stack(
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
                  ],
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 16,
                  child: SafeArea(
                    top: false,
                    child: _FloatingGlassTabBar(
                      selectedIndex: _selectedTab,
                      onSelect: (index) => setState(() => _selectedTab = index),
                    ),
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
          child: Row(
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
    );
  }
}
