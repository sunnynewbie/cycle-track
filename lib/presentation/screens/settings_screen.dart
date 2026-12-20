import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/repositories/ride_repository.dart';
import '../bloc/ride/ride_bloc.dart';
import '../bloc/ride/ride_event.dart';
import '../bloc/ride/ride_state.dart';
import '../theme/app_colors.dart';
import '../widgets/app_button.dart';
import '../widgets/app_card.dart';
import '../widgets/app_list_row.dart';
import '../widgets/app_section_header.dart';
import '../widgets/app_segment.dart';
import '../widgets/screen_header.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  bool _locationGranted = false;
  bool _notificationsGranted = false;
  bool _gpsEnabled = false;
  LiveUpdatesStatus _liveUpdates = LiveUpdatesStatus.unsupported;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatuses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatuses();
    }
  }

  Future<void> _refreshStatuses() async {
    final repo = context.read<RideRepository>();
    try {
      final results = await Future.wait([
        repo.checkLocationPermission(),
        repo.checkNotificationPermission(),
        repo.isGpsEnabled(),
      ]);
      final liveUpdates = await repo.getLiveUpdatesStatus();
      if (!mounted) return;
      setState(() {
        _locationGranted = results[0];
        _notificationsGranted = results[1];
        _gpsEnabled = results[2];
        _liveUpdates = liveUpdates;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _handleLocationTap() async {
    HapticFeedback.selectionClick();
    final repo = context.read<RideRepository>();
    if (_locationGranted) {
      await repo.openAppSettings();
      return;
    }
    final granted = await repo.requestLocationPermission();
    if (!granted) {
      await repo.openAppSettings();
    }
    await _refreshStatuses();
  }

  Future<void> _handleNotificationTap() async {
    HapticFeedback.selectionClick();
    final repo = context.read<RideRepository>();
    if (_notificationsGranted) {
      await repo.openAppSettings();
      return;
    }
    final granted = await repo.requestNotificationPermission();
    if (!granted) {
      await repo.openAppSettings();
    }
    await _refreshStatuses();
  }

  Future<void> _handleLiveUpdatesTap() async {
    HapticFeedback.selectionClick();
    await context.read<RideRepository>().openLiveUpdatesSettings();
    await _refreshStatuses();
  }

  Future<void> _handleGpsTap() async {
    HapticFeedback.selectionClick();
    await context.read<RideRepository>().openLocationSettings();
    await _refreshStatuses();
  }

  /// Flips a voice setting. Turning one on speaks a short sample, so the
  /// rider hears the volume and learns right away if the phone can't speak.
  Future<void> _handleVoiceToggle(bool on, RideEvent toggle, String sample) async {
    HapticFeedback.selectionClick();
    final bloc = context.read<RideBloc>();
    final repo = context.read<RideRepository>();
    bloc.add(toggle);
    if (!on || await repo.speak(sample) || !mounted) return;
    bloc.add(toggle);
    await showCupertinoDialog<void>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('Voice Unavailable'),
        content: const Text(
          'This phone has no working text-to-speech engine. Install or turn one '
          'on in Android settings, then try again.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _handleWeightTap(double currentKg, bool isMetric) async {
    HapticFeedback.selectionClick();
    final displayed =
        isMetric ? currentKg.round() : (currentKg * 2.20462).round();
    final controller = TextEditingController(text: displayed.toString());
    final result = await showCupertinoDialog<double>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: const Text('Rider Weight'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: controller,
            keyboardType: TextInputType.number,
            autofocus: true,
            suffix: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(isMetric ? 'kg' : 'lb'),
            ),
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () {
              final entered = double.tryParse(controller.text);
              if (entered == null || entered <= 0) {
                Navigator.pop(dialogContext);
                return;
              }
              final kg = isMetric ? entered : entered / 2.20462;
              Navigator.pop(dialogContext, kg);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null && mounted) {
      context.read<RideBloc>().add(RideWeightChanged(result));
    }
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoPageScaffold(
      child: Column(
        children: [
          ScreenHeader(
            title: 'Settings',
            actions: [
              AppIconButton(
                icon: CupertinoIcons.refresh,
                semanticLabel: 'Refresh permissions',
                onPressed: _refreshStatuses,
              ),
            ],
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AppSectionHeader(title: 'Ride options'),
                  const SizedBox(height: 8),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        BlocSelector<RideBloc, RideState, bool>(
                          selector: (state) => state.isMetric,
                          builder: (context, isMetric) => AppListRow(
                            icon: CupertinoIcons.speedometer,
                            title: 'Units',
                            wrapSemantics: false,
                            trailing: AppSegmentedControl<bool>(
                              semanticsLabel: 'Distance and speed units',
                              values: const [true, false],
                              selected: isMetric,
                              labelOf: (metric) => metric ? 'km' : 'mi',
                              onSelect: (_) {
                                HapticFeedback.selectionClick();
                                context.read<RideBloc>().add(const RideUnitsToggled());
                              },
                            ),
                            showDivider: true,
                          ),
                        ),
                        BlocSelector<RideBloc, RideState, bool>(
                          selector: (state) => state.isFullScreen,
                          builder: (context, isFullScreen) => AppListRow(
                            icon: CupertinoIcons.fullscreen,
                            title: 'Full-Screen GPS Mode',
                            wrapSemantics: false,
                            trailing: _AppSwitch(
                              value: isFullScreen,
                              onChanged: (_) {
                                HapticFeedback.selectionClick();
                                context.read<RideBloc>().add(const RideFullScreenToggled());
                              },
                            ),
                            showDivider: true,
                          ),
                        ),
                        BlocSelector<RideBloc, RideState, bool>(
                          selector: (state) => state.autoPauseEnabled,
                          builder: (context, autoPause) => AppListRow(
                            icon: CupertinoIcons.pause_circle,
                            title: 'Auto-Pause',
                            subtitle: 'Pause when you stop, resume when you move',
                            wrapSemantics: false,
                            trailing: _AppSwitch(
                              value: autoPause,
                              onChanged: (_) {
                                HapticFeedback.selectionClick();
                                context.read<RideBloc>().add(const RideAutoPauseToggled());
                              },
                            ),
                            showDivider: true,
                          ),
                        ),
                        BlocSelector<RideBloc, RideState, (double, bool)>(
                          selector: (state) => (state.riderWeightKg, state.isMetric),
                          builder: (context, data) {
                            final (weightKg, isMetric) = data;
                            final displayValue = isMetric
                                ? '${weightKg.round()} kg'
                                : '${(weightKg * 2.20462).round()} lb';
                            return AppListRow(
                              icon: CupertinoIcons.person_crop_circle,
                              title: 'Weight',
                              semanticLabel: 'Weight, $displayValue',
                              trailing: _actionTrailing(context, displayValue),
                              onTap: () => _handleWeightTap(weightKg, isMetric),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const AppSectionHeader(title: 'Voice'),
                  const SizedBox(height: 8),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        BlocSelector<RideBloc, RideState, ({bool on, bool isMetric})>(
                          selector: (state) => (on: state.announceDistance, isMetric: state.isMetric),
                          builder: (context, data) => AppListRow(
                            icon: CupertinoIcons.speaker_2_fill,
                            title: data.isMetric ? 'Announce Kilometers' : 'Announce Miles',
                            subtitle: 'Distance, time and average speed',
                            wrapSemantics: false,
                            trailing: _AppSwitch(
                              value: data.on,
                              onChanged: (on) => _handleVoiceToggle(
                                on,
                                const RideAnnounceDistanceToggled(),
                                'Distance announcements on.',
                              ),
                            ),
                            showDivider: true,
                          ),
                        ),
                        BlocSelector<RideBloc, RideState, bool>(
                          selector: (state) => state.announceEvents,
                          builder: (context, on) => AppListRow(
                            icon: CupertinoIcons.flag_fill,
                            title: 'Announce Ride Events',
                            subtitle: 'Start, pause, resume and finish',
                            wrapSemantics: false,
                            trailing: _AppSwitch(
                              value: on,
                              onChanged: (on) => _handleVoiceToggle(
                                on,
                                const RideAnnounceEventsToggled(),
                                'Ride event announcements on.',
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const AppSectionHeader(title: 'Permissions'),
                  const SizedBox(height: 8),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        _permissionRow(
                          context,
                          icon: CupertinoIcons.location_fill,
                          title: 'Location Access',
                          subtitle: 'Required for GPS speed & route tracking',
                          granted: _locationGranted,
                          loading: _loading,
                          grantedText: 'Granted',
                          deniedText: 'Required',
                          onTap: _handleLocationTap,
                          showDivider: true,
                        ),
                        _permissionRow(
                          context,
                          icon: CupertinoIcons.bell_fill,
                          title: 'Notifications',
                          subtitle: 'Live ride status & background service',
                          granted: _notificationsGranted,
                          loading: _loading,
                          grantedText: 'Allowed',
                          deniedText: 'Off',
                          onTap: _handleNotificationTap,
                          showDivider: true,
                        ),
                        // Android 16+ only: the ride as a status-bar chip,
                        // Samsung Now Bar, OnePlus Live Alerts and similar.
                        if (_liveUpdates != LiveUpdatesStatus.unsupported)
                          _permissionRow(
                            context,
                            icon: CupertinoIcons.capsule_fill,
                            title: 'Live Updates',
                            subtitle: 'Ride speed in the status bar while you ride',
                            granted: _liveUpdates == LiveUpdatesStatus.allowed,
                            loading: _loading,
                            grantedText: 'On',
                            deniedText: 'Off',
                            onTap: _handleLiveUpdatesTap,
                            showDivider: true,
                          ),
                        _permissionRow(
                          context,
                          icon: CupertinoIcons.antenna_radiowaves_left_right,
                          title: 'Device GPS',
                          subtitle: 'Android Location Services',
                          granted: _gpsEnabled,
                          loading: _loading,
                          grantedText: 'Enabled',
                          deniedText: 'Off',
                          onTap: _handleGpsTap,
                          showDivider: true,
                        ),
                        AppListRow(
                          icon: CupertinoIcons.slider_horizontal_3,
                          title: 'Open Android App Settings',
                          trailing: const CupertinoListTileChevron(),
                          onTap: () {
                            HapticFeedback.selectionClick();
                            context.read<RideRepository>().openAppSettings();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const AppSectionHeader(title: 'Data & backup'),
                  const SizedBox(height: 8),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        _infoRow(
                          context,
                          'Storage',
                          'This device only',
                          showDivider: true,
                        ),
                        AppListRow(
                          icon: CupertinoIcons.cloud_upload,
                          title: 'Back Up Rides',
                          subtitle:
                              'Rides live only on this phone. Enable Android Backup, or '
                              'export a ride (share icon on its detail screen) so a '
                              'reinstall or device change never loses your history.',
                          onTap: () {
                            HapticFeedback.selectionClick();
                            context.read<RideRepository>().openAppSettings();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const AppSectionHeader(title: 'About'),
                  const SizedBox(height: 8),
                  AppCard(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        _infoRow(context, 'App Name', 'Cycle Track', showDivider: true),
                        _infoRow(context, 'GPS Engine', 'Native LocationManager'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A switch that is lime when on, with a dark thumb so it reads clearly.
class _AppSwitch extends StatelessWidget {
  const _AppSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return CupertinoSwitch(
      value: value,
      activeTrackColor: AppColors.accent(context),
      thumbColor: AppColors.onAccent,
      inactiveThumbColor: CupertinoColors.white,
      onChanged: onChanged,
    );
  }
}

/// A tappable permission row using the shared [AppListRow]: an icon
/// badge, title/subtitle, and a colored granted/denied status pill.
Widget _permissionRow(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String subtitle,
  required bool granted,
  required bool loading,
  required String grantedText,
  required String deniedText,
  required VoidCallback onTap,
  bool showDivider = false,
}) {
  final statusColor = granted ? AppColors.success(context) : AppColors.danger(context);
  final statusText = loading ? '...' : (granted ? grantedText : deniedText);

  return AppListRow(
    icon: icon,
    title: title,
    subtitle: subtitle,
    onTap: onTap,
    showDivider: showDivider,
    semanticLabel: '$title, $statusText. $subtitle',
    trailing: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceRaised(context),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        statusText,
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: statusColor),
      ),
    ),
  );
}

/// The trailing value + chevron used by a tappable "action" [AppListRow]
/// (e.g. the Weight row): a muted value followed by a disclosure chevron.
Widget _actionTrailing(BuildContext context, String value) {
  final mutedColor = AppColors.secondaryLabel(context);
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(value, style: TextStyle(fontSize: 15, color: mutedColor)),
      const SizedBox(width: 6),
      const CupertinoListTileChevron(),
    ],
  );
}

/// A static label/value row using the shared [AppListRow].
Widget _infoRow(BuildContext context, String label, String value, {bool showDivider = false}) {
  final valueColor = AppColors.secondaryLabel(context);
  return AppListRow(
    title: label,
    showDivider: showDivider,
    trailing: Text(value, style: TextStyle(fontSize: 15, color: valueColor)),
  );
}
