import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
import 'presentation/screens/settings_screen.dart';
import 'presentation/theme/app_colors.dart';
import 'presentation/widgets/app_text.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final license = await rootBundle.loadString('assets/fonts/Overpass-OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Overpass'], license);
  });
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
            theme: AppColors.theme,
            home: BlocSelector<RideBloc, RideState, bool>(
              // While riding the tabs make way for bigger numbers. Pausing by
              // hand brings them back; an auto-pause doesn't, so the buttons
              // never move on their own.
              selector: (state) =>
                  state.isFullScreen ||
                  state.status == RideStatus.recording ||
                  state.isAutoPaused,
              builder: (context, rideOwnsScreen) {
                final showTabBar = !(rideOwnsScreen && _selectedTab == 0);
                return AnnotatedRegion<SystemUiOverlayStyle>(
                  value: AppColors.systemOverlay(context),
                  child: ColoredBox(
                    color: AppColors.background(context),
                    child: Column(
                      children: [
                        Expanded(
                          // The tab bar already covers the bottom inset.
                          child: MediaQuery.removePadding(
                            context: context,
                            removeBottom: showTabBar,
                            // Keeps every screen clear of a landscape cutout.
                            child: SafeArea(
                              top: false,
                              bottom: false,
                              child: IndexedStack(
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
                            ),
                          ),
                        ),
                        if (showTabBar)
                          _TabBar(
                            selectedIndex: _selectedTab,
                            onSelect: (index) => setState(() => _selectedTab = index),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.selectedIndex, required this.onSelect});

  final int selectedIndex;
  final ValueChanged<int> onSelect;

  static const _tabs = ['Ride', 'History', 'Settings'];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.background(context),
        border: Border(top: BorderSide(color: AppColors.separator(context))),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (final (index, label) in _tabs.indexed)
              Expanded(
                child: _TabItem(
                  label: label,
                  selected: index == selectedIndex,
                  onTap: () => onSelect(index),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _TabItem extends StatelessWidget {
  const _TabItem({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 60,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(
                color: selected ? AppColors.accent(context) : const Color(0x00000000),
                width: 5,
              ),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AppText(
              label,
              role: selected ? AppTextRole.tabLabelSelected : AppTextRole.tabLabel,
              color: selected
                  ? AppColors.label(context)
                  : AppColors.secondaryLabel(context),
            ),
          ),
        ),
      ),
    );
  }
}
