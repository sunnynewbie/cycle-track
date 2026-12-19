import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/repositories/ride_repository.dart';
import '../bloc/ride/ride_bloc.dart';
import '../bloc/ride/ride_event.dart';
import '../bloc/ride/ride_state.dart';
import '../theme/app_colors.dart';
import '../widgets/glass_list_row.dart';
import '../widgets/glass_section_header.dart';
import '../widgets/glass_surface.dart';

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
    final navGlassColor = AppColors.navGlass(context);

    return CupertinoPageScaffold(
      backgroundColor: CupertinoColors.transparent,
      child: GlassAmbientBackground(
        child: CustomScrollView(
          slivers: [
            CupertinoSliverNavigationBar(
              backgroundColor: navGlassColor,
              border: null,
              largeTitle: const Text('Settings'),
              trailing: Semantics(
                label: 'Refresh permissions',
                button: true,
                child: GlassSurface(
                  borderRadius: 999,
                  interactive: true,
                  child: CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(34, 34),
                    onPressed: _refreshStatuses,
                    child: const Icon(CupertinoIcons.refresh, size: 17),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  GlassSectionHeader(title: 'PERMISSIONS'),
                  const SizedBox(height: 8),
                  GlassSurface(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        _permissionRow(
                          context,
                          icon: CupertinoIcons.location_fill,
                          iconColor: CupertinoColors.systemBlue,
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
                          iconColor: CupertinoColors.systemOrange,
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
                            iconColor: CupertinoColors.systemPink,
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
                          iconColor: CupertinoColors.systemGreen,
                          title: 'Device GPS',
                          subtitle: 'Android Location Services',
                          granted: _gpsEnabled,
                          loading: _loading,
                          grantedText: 'Enabled',
                          deniedText: 'Off',
                          onTap: _handleGpsTap,
                          showDivider: true,
                        ),
                        GlassListRow(
                          icon: CupertinoIcons.slider_horizontal_3,
                          iconColor: CupertinoColors.systemIndigo,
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
                  GlassSectionHeader(title: 'RIDE OPTIONS'),
                  const SizedBox(height: 8),
                  GlassSurface(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        BlocSelector<RideBloc, RideState, bool>(
                          selector: (state) => state.isMetric,
                          builder: (context, isMetric) => GlassListRow(
                            icon: CupertinoIcons.speedometer,
                            iconColor: CupertinoColors.systemBlue,
                            title: 'Use Metric Units (km, km/h)',
                            wrapSemantics: false,
                            trailing: CupertinoSwitch(
                              value: isMetric,
                              onChanged: (_) {
                                HapticFeedback.selectionClick();
                                context.read<RideBloc>().add(const RideUnitsToggled());
                              },
                            ),
                            showDivider: true,
                          ),
                        ),
                        BlocSelector<RideBloc, RideState, bool>(
                          selector: (state) => state.isFullScreen,
                          builder: (context, isFullScreen) => GlassListRow(
                            icon: CupertinoIcons.fullscreen,
                            iconColor: CupertinoColors.systemTeal,
                            title: 'Full-Screen GPS Mode',
                            wrapSemantics: false,
                            trailing: CupertinoSwitch(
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
                          builder: (context, autoPause) => GlassListRow(
                            icon: CupertinoIcons.pause_circle,
                            iconColor: CupertinoColors.systemOrange,
                            title: 'Auto-Pause',
                            subtitle: 'Pause when you stop, resume when you move',
                            wrapSemantics: false,
                            trailing: CupertinoSwitch(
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
                            return GlassListRow(
                              icon: CupertinoIcons.person_crop_circle,
                              iconColor: CupertinoColors.systemPurple,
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
                  GlassSectionHeader(title: 'DATA & BACKUP'),
                  const SizedBox(height: 8),
                  GlassSurface(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        _infoRow(
                          context,
                          'Storage',
                          'This device only',
                          showDivider: true,
                        ),
                        GlassListRow(
                          icon: CupertinoIcons.cloud_upload,
                          iconColor: CupertinoColors.systemBlue,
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
                  GlassSectionHeader(title: 'ABOUT'),
                  const SizedBox(height: 8),
                  GlassSurface(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        _infoRow(context, 'App Name', 'Cycle Track', showDivider: true),
                        _infoRow(context, 'GPS Engine', 'Native LocationManager'),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// A tappable permission row using the shared [GlassListRow]: an icon
/// badge, title/subtitle, and a colored granted/denied status pill.
Widget _permissionRow(
  BuildContext context, {
  required IconData icon,
  required Color iconColor,
  required String title,
  required String subtitle,
  required bool granted,
  required bool loading,
  required String grantedText,
  required String deniedText,
  required VoidCallback onTap,
  bool showDivider = false,
}) {
  final statusColor = CupertinoDynamicColor.resolve(
    granted ? CupertinoColors.systemGreen : CupertinoColors.systemRed,
    context,
  );
  final statusText = loading ? '...' : (granted ? grantedText : deniedText);

  return GlassListRow(
    icon: icon,
    iconColor: iconColor,
    title: title,
    subtitle: subtitle,
    onTap: onTap,
    showDivider: showDivider,
    semanticLabel: '$title, $statusText. $subtitle',
    trailing: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        statusText,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: statusColor),
      ),
    ),
  );
}

/// The trailing value + chevron used by a tappable "action" [GlassListRow]
/// (e.g. the Weight row): a muted value followed by a disclosure chevron.
Widget _actionTrailing(BuildContext context, String value) {
  final mutedColor = CupertinoColors.secondaryLabel.resolveFrom(context);
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(value, style: TextStyle(fontSize: 15, color: mutedColor)),
      const SizedBox(width: 6),
      const CupertinoListTileChevron(),
    ],
  );
}

/// A static label/value row using the shared [GlassListRow].
Widget _infoRow(BuildContext context, String label, String value, {bool showDivider = false}) {
  final valueColor = CupertinoColors.secondaryLabel.resolveFrom(context);
  return GlassListRow(
    title: label,
    showDivider: showDivider,
    trailing: Text(value, style: TextStyle(fontSize: 15, color: valueColor)),
  );
}
