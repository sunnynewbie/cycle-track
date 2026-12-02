import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/repositories/ride_repository.dart';
import '../bloc/ride/ride_bloc.dart';
import '../bloc/ride/ride_event.dart';
import '../bloc/ride/ride_state.dart';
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
      if (!mounted) return;
      setState(() {
        _locationGranted = results[0];
        _notificationsGranted = results[1];
        _gpsEnabled = results[2];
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
    final isDark = CupertinoTheme.brightnessOf(context) == Brightness.dark;
    final navGlassColor = isDark
        ? const Color(0xFF0E1525).withValues(alpha: 0.72)
        : const Color(0xFFF2F6FC).withValues(alpha: 0.72);
    final headerColor = CupertinoColors.secondaryLabel.resolveFrom(context);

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
                  _SectionHeader(title: 'PERMISSIONS', color: headerColor),
                  const SizedBox(height: 8),
                  GlassSurface(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        _PermissionRow(
                          icon: CupertinoIcons.location_fill,
                          iconColor: CupertinoColors.systemBlue,
                          title: 'Location Access',
                          subtitle: 'Required for GPS speed & route tracking',
                          granted: _locationGranted,
                          loading: _loading,
                          grantedText: 'Granted',
                          deniedText: 'Required',
                          onTap: _handleLocationTap,
                        ),
                        _Divider(),
                        _PermissionRow(
                          icon: CupertinoIcons.bell_fill,
                          iconColor: CupertinoColors.systemOrange,
                          title: 'Notifications',
                          subtitle: 'Live ride status & background service',
                          granted: _notificationsGranted,
                          loading: _loading,
                          grantedText: 'Allowed',
                          deniedText: 'Off',
                          onTap: _handleNotificationTap,
                        ),
                        _Divider(),
                        _PermissionRow(
                          icon: CupertinoIcons.antenna_radiowaves_left_right,
                          iconColor: CupertinoColors.systemGreen,
                          title: 'Device GPS',
                          subtitle: 'Android Location Services',
                          granted: _gpsEnabled,
                          loading: _loading,
                          grantedText: 'Enabled',
                          deniedText: 'Off',
                          onTap: _handleGpsTap,
                        ),
                        _Divider(),
                        _ActionRow(
                          icon: CupertinoIcons.slider_horizontal_3,
                          iconColor: CupertinoColors.systemIndigo,
                          title: 'Open Android App Settings',
                          onTap: () {
                            HapticFeedback.selectionClick();
                            context.read<RideRepository>().openAppSettings();
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _SectionHeader(title: 'RIDE OPTIONS', color: headerColor),
                  const SizedBox(height: 8),
                  GlassSurface(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        BlocSelector<RideBloc, RideState, bool>(
                          selector: (state) => state.isMetric,
                          builder: (context, isMetric) => _SwitchRow(
                            icon: CupertinoIcons.speedometer,
                            iconColor: CupertinoColors.systemBlue,
                            title: 'Use Metric Units (km, km/h)',
                            value: isMetric,
                            onChanged: (_) {
                              HapticFeedback.selectionClick();
                              context.read<RideBloc>().add(const RideUnitsToggled());
                            },
                          ),
                        ),
                        _Divider(),
                        BlocSelector<RideBloc, RideState, bool>(
                          selector: (state) => state.isFullScreen,
                          builder: (context, isFullScreen) => _SwitchRow(
                            icon: CupertinoIcons.fullscreen,
                            iconColor: CupertinoColors.systemTeal,
                            title: 'Full-Screen GPS Mode',
                            value: isFullScreen,
                            onChanged: (_) {
                              HapticFeedback.selectionClick();
                              context.read<RideBloc>().add(const RideFullScreenToggled());
                            },
                          ),
                        ),
                        _Divider(),
                        BlocSelector<RideBloc, RideState, (double, bool)>(
                          selector: (state) => (state.riderWeightKg, state.isMetric),
                          builder: (context, data) {
                            final (weightKg, isMetric) = data;
                            final displayValue = isMetric
                                ? '${weightKg.round()} kg'
                                : '${(weightKg * 2.20462).round()} lb';
                            return _ActionRow(
                              icon: CupertinoIcons.person_crop_circle,
                              iconColor: CupertinoColors.systemPurple,
                              title: 'Weight',
                              trailing: displayValue,
                              onTap: () => _handleWeightTap(weightKg, isMetric),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  _SectionHeader(title: 'ABOUT', color: headerColor),
                  const SizedBox(height: 8),
                  GlassSurface(
                    borderRadius: 22,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(
                      children: [
                        const _InfoRow(label: 'App Name', value: 'Cycle Track'),
                        _Divider(),
                        const _InfoRow(
                          label: 'GPS Engine',
                          value: 'Native LocationManager',
                        ),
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
          color: color,
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.granted,
    required this.loading,
    required this.grantedText,
    required this.deniedText,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool granted;
  final bool loading;
  final String grantedText;
  final String deniedText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final mutedColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    final statusColor = CupertinoDynamicColor.resolve(
      granted ? CupertinoColors.systemGreen : CupertinoColors.systemRed,
      context,
    );
    final statusText = loading ? '...' : (granted ? grantedText : deniedText);

    return Semantics(
      button: true,
      label: '$title, $statusText. $subtitle',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 17, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: labelColor,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 12, color: mutedColor),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final VoidCallback onTap;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final mutedColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    return Semantics(
      button: true,
      label: trailing == null ? title : '$title, $trailing',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 17, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                    color: labelColor,
                  ),
                ),
              ),
              if (trailing != null) ...[
                Text(
                  trailing!,
                  style: TextStyle(fontSize: 15, color: mutedColor),
                ),
                const SizedBox(width: 6),
              ],
              const CupertinoListTileChevron(),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: labelColor,
              ),
            ),
          ),
          CupertinoSwitch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final valueColor = CupertinoColors.secondaryLabel.resolveFrom(context);
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: TextStyle(fontSize: 15, color: labelColor)),
            Text(value, style: TextStyle(fontSize: 15, color: valueColor)),
          ],
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 0.5,
      color: CupertinoColors.separator.resolveFrom(context).withValues(alpha: 0.35),
    );
  }
}
