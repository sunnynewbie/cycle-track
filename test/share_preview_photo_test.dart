import 'dart:convert';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/domain/repositories/ride_repository.dart';
import 'package:cycle_track/presentation/screens/share_preview_screen.dart';
import 'package:cycle_track/presentation/widgets/share_card.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_ride_repository.dart';

/// A valid 1x1 PNG, standing in for a photo the rider picked from the gallery.
final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

const _ride = Ride(
  startedAtMs: 1700000000000,
  endedAtMs: 1700003600000,
  durationMs: 3600000,
  distanceMeters: 20000,
  avgSpeedMps: 5.5,
  maxSpeedMps: 9,
  elevationGainMeters: 120,
  caloriesKcal: 500,
);

void main() {
  testWidgets('Rider adds and removes a background photo on the share card',
      (tester) async {
    final repo = FakeRideRepository();
    var pickCount = 0;

    await tester.pumpWidget(
      RepositoryProvider<RideRepository>.value(
        value: repo,
        child: CupertinoApp(
          home: SharePreviewScreen(
            ride: _ride,
            points: const [],
            isMetric: true,
            pickPhoto: () async {
              pickCount++;
              return _tinyPng;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    ShareCardWidget card() =>
        tester.widget<ShareCardWidget>(find.byType(ShareCardWidget));

    // No photo to start with; the theme picker is available.
    expect(card().background, isNull);
    expect(find.text('Add photo'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);

    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    expect(pickCount, 1);
    expect(card().background, _tinyPng);
    expect(find.text('Remove photo'), findsOneWidget);
    // A photo always uses the dark look, so the theme choice is hidden.
    expect(find.text('Light'), findsNothing);

    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    expect(card().background, isNull);
    expect(find.text('Add photo'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);

    // Stickers are transparent by design, so they offer no photo option.
    await tester.tap(find.text('Sticker'));
    await tester.pumpAndSettle();
    expect(find.text('Add photo'), findsNothing);

    await repo.dispose();
  });
}
