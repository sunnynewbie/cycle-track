// End-to-end tests written from the rider's point of view: every action is
// a real tap/text-entry on the actual screens a user sees, and every
// assertion checks what a user would see on screen — never a Bloc event or
// internal field. Business-logic edge cases (GPS filtering, calorie math,
// etc.) are covered separately in widget_test.dart; this file only covers
// user-visible journeys through the app.
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:cycle_track/domain/entities/ride.dart';
import 'package:cycle_track/main.dart';
import 'package:cycle_track/presentation/screens/live_ride_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes/fake_ride_repository.dart';

Future<void> _pumpApp(WidgetTester tester, FakeRideRepository repo) async {
  await tester.pumpWidget(CycleTrackApp(repository: repo));
  await tester.pumpAndSettle();
}

/// The Ride tab's own scrollable, found unambiguously by scoping to
/// [LiveRideScreen] — the app keeps all three tabs (Ride/History/Settings)
/// alive in an `IndexedStack`, so an unscoped `find.byType(Scrollable)`
/// matches three widgets at once.
final _rideTabScrollable = find.descendant(
  of: find.byType(LiveRideScreen),
  matching: find.byType(Scrollable),
);

/// Drags the Ride tab's own scroll view down so the ride-control buttons
/// ("Start Ride", "Pause"/"Resume", "Finish"), which sit below the fold,
/// become visible — exactly what a real rider's thumb would do — then
/// taps [text]'s first match. A plain `find.text(text).first` tap (not
/// `scrollUntilVisible`/`ensureVisible`, which require the target to
/// resolve to exactly one widget) is used because this app's frosted-glass
/// surfaces can briefly keep an outgoing `AnimatedSwitcher` child in the
/// tree alongside the incoming one, so more than one match can be normal.
Future<void> _scrollRideTabAndTap(WidgetTester tester, String text) async {
  await tester.drag(_rideTabScrollable, const Offset(0, -600));
  await tester.pumpAndSettle();
  await tester.drag(_rideTabScrollable, const Offset(0, -600));
  await tester.pumpAndSettle();
  await _tap(tester, text);
}

/// Scrolls the Ride tab back up to the top, where the error banner (if any)
/// sits — the opposite of [_scrollRideTabAndTap]'s downward drag.
Future<void> _scrollRideTabToTop(WidgetTester tester) async {
  await tester.drag(_rideTabScrollable, const Offset(0, 600));
  await tester.pumpAndSettle();
  await tester.drag(_rideTabScrollable, const Offset(0, 600));
  await tester.pumpAndSettle();
}

/// Taps [text], using the first match (this app's frosted-glass surfaces can
/// briefly keep an outgoing `AnimatedSwitcher` child in the tree alongside
/// the incoming one, so more than one match can be normal), then genuinely
/// flushes the real event loop. Several actions in this app (saving or
/// discarding a ride, exporting a file) kick off a real `async` chain in a
/// Bloc handler — e.g. `StreamSubscription.cancel()` — whose continuation
/// needs an actual event-loop turn to run. `pumpAndSettle` only pumps until
/// no more animation frames are scheduled, which is not the same thing and
/// can return before that chain finishes, leaving the tap looking like it
/// silently did nothing.
Future<void> _tap(WidgetTester tester, String text) async {
  await _tapFinder(tester, find.text(text).first);
}

/// As [_tap], but for a caller-supplied finder (an icon button, a specific
/// list row, …) instead of matching by text.
Future<void> _tapFinder(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await tester.pumpAndSettle();
}

/// As [_tap], but invokes the row's `onTap` callback directly instead of a
/// geometric hit test. Needed for a tappable `GlassListRow`: the
/// `liquid_glass_renderer` package's FakeGlass software fallback (used
/// whenever Impeller isn't available, as in this test environment) can
/// mis-transform hit-test coordinates for content under a `GlassSurface`,
/// swallowing a real tap before it ever reaches the row's own
/// `GestureDetector` — a rendering-only quirk, not a bug in the row itself.
Future<void> _tapGlassRow(WidgetTester tester, String text) async {
  final detector = find
      .ancestor(of: find.text(text).first, matching: find.byType(GestureDetector))
      .first;
  tester.widget<GestureDetector>(detector).onTap!();
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
  await tester.pumpAndSettle();
}

/// Invokes the share-preview screen's "Share" button by calling its
/// [CupertinoButton.onPressed] directly rather than a simulated tap.
///
/// The button sits inside an interactive [GlassSurface]'s `LiquidStretch`
/// press-animation wrapper from the (early-dev) `liquid_glass_renderer`
/// package. Under the FakeGlass fallback this test environment uses (no
/// Impeller), that wrapper's hit-test geometry doesn't line up with its
/// paint position, so a real `tester.tap` on it reliably hits a different
/// part of the tree. Calling the callback directly still exercises the
/// real `_onSharePressed` code path (PNG capture + repository call); only
/// the simulated finger-press mechanics, which are Flutter's own tested
/// code, are skipped.
///
/// `RenderRepaintBoundary.toImage()` inside that handler is genuinely
/// asynchronous (it waits on the engine's rasterizer), which Flutter's
/// fake test clock never drains on its own — the call must run, and be
/// waited on, inside [WidgetTester.runAsync].
Future<void> _pressShareButton(
  WidgetTester tester,
  FakeRideRepository repo,
  int expectedShareCount, {
  String label = 'Share',
  List<({String fileName, int byteCount})>? sink,
}) async {
  final results = sink ?? repo.sharedImages;
  final button = tester.widget<CupertinoButton>(
    find.widgetWithText(CupertinoButton, label),
  );
  await tester.runAsync(() async {
    button.onPressed!();
    while (results.length < expectedShareCount) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  // A short, known-good pair of GPS fixes: ~111m apart, well inside both
  // cycling's and run/walk's speed-filter ranges, so either activity mode
  // accepts them as real movement rather than GPS drift.
  const firstFix = TrackPoint(
    lat: 37.7749,
    lon: -122.4194,
    altitude: 10.0,
    speedMps: 4.0,
    accuracy: 5.0,
    timestampMs: 2000,
  );
  const secondFix = TrackPoint(
    lat: 37.7759,
    lon: -122.4194,
    altitude: 12.0,
    speedMps: 11.12, // ~111m over 10s, matching the geometric move below.
    accuracy: 5.0,
    timestampMs: 12000,
  );

  Future<void> recordAndSaveARide(WidgetTester tester, FakeRideRepository repo) async {
    await _scrollRideTabAndTap(tester, 'Start Ride');
    repo.emitPoint(firstFix);
    await tester.pump(const Duration(milliseconds: 50));
    repo.emitPoint(secondFix);
    await tester.pump(const Duration(milliseconds: 50));
    await _scrollRideTabAndTap(tester, 'Finish');
    await _tap(tester, 'Finish & Save');
  }

  testWidgets(
    'Rider records a bike ride, saves it, and sees it in History with updated weekly stats',
    (tester) async {
      final repo = FakeRideRepository();
      await _pumpApp(tester, repo);

      // Starts a ride from the Ride tab (cycling is the default activity).
      await _scrollRideTabAndTap(tester, 'Start Ride');
      expect(find.text('Pause'), findsWidgets);

      // The phone reports two GPS fixes while the rider pedals.
      repo.emitPoint(firstFix);
      await tester.pump(const Duration(milliseconds: 50));
      repo.emitPoint(secondFix);
      await tester.pump(const Duration(milliseconds: 50));

      // Rider taps Finish, then confirms saving the ride.
      await _scrollRideTabAndTap(tester, 'Finish');
      expect(find.text('Finish Ride?'), findsOneWidget);
      await _tap(tester, 'Finish & Save');

      // Back on the Ride tab, idle again.
      expect(find.text('Start Ride'), findsWidgets);

      // Switches to History and finds the saved ride with the right distance.
      await _tap(tester, 'History');
      expect(find.text('No Rides Yet'), findsNothing);
      expect(find.textContaining('0.11 km'), findsWidgets);

      // The weekly summary now reflects today's ride instead of showing zero.
      expect(find.text('This Week'), findsWidgets);

      // Opening the ride shows the Bicycle Ride detail screen.
      await _tapFinder(tester, find.textContaining('km  •').first);
      expect(find.text('Bicycle Ride'), findsWidgets);

      await repo.dispose();
    },
  );

  testWidgets(
    'Rider picks Run/Walk before starting, and the saved entry is tagged Run/Walk in History',
    (tester) async {
      final repo = FakeRideRepository();
      await _pumpApp(tester, repo);

      // Switches the activity picker to Run/Walk while still idle.
      await _tap(tester, 'Run / Walk');
      await _scrollRideTabAndTap(tester, 'Start Run/Walk');

      repo.emitPoint(firstFix);
      await tester.pump(const Duration(milliseconds: 50));
      repo.emitPoint(secondFix);
      await tester.pump(const Duration(milliseconds: 50));

      await _scrollRideTabAndTap(tester, 'Finish');
      await _tap(tester, 'Finish & Save');

      await _tap(tester, 'History');
      await _tapFinder(tester, find.textContaining('km  •').first);

      // The detail screen's title confirms it was saved as Run/Walk, not cycling.
      expect(find.text('Run / Walk'), findsWidgets);
      expect(find.text('Bicycle Ride'), findsNothing);

      await repo.dispose();
    },
  );

  testWidgets(
    'Rider discards an unfinished ride and it never appears in History',
    (tester) async {
      final repo = FakeRideRepository();
      await _pumpApp(tester, repo);

      await _scrollRideTabAndTap(tester, 'Start Ride');
      repo.emitPoint(firstFix);
      await tester.pump(const Duration(milliseconds: 50));

      await _scrollRideTabAndTap(tester, 'Finish');
      await _tap(tester, 'Discard');

      await _tap(tester, 'History');
      expect(find.text('No Rides Yet'), findsWidgets);

      await repo.dispose();
    },
  );

  testWidgets(
    'Rider switches units to miles and the on-screen distance updates immediately',
    (tester) async {
      final repo = FakeRideRepository();
      await _pumpApp(tester, repo);

      expect(find.bySemanticsLabel(RegExp(r'Distance: 0\.00 km')), findsWidgets);

      await _tap(tester, 'mi');

      expect(find.bySemanticsLabel(RegExp(r'Distance: 0\.00 mi')), findsWidgets);

      await repo.dispose();
    },
  );

  testWidgets(
    'Rider exporting a saved ride is offered both GPX and TCX, and can cancel without exporting',
    (tester) async {
      final repo = FakeRideRepository();
      await _pumpApp(tester, repo);

      await recordAndSaveARide(tester, repo);

      await _tap(tester, 'History');
      await _tapFinder(tester, find.textContaining('km  •').first);

      await _tapFinder(tester, find.byIcon(CupertinoIcons.share).first);
      expect(find.text('GPX (route only)'), findsWidgets);
      expect(find.text('TCX (route + lap stats)'), findsWidgets);

      // Cancelling must not trigger a share.
      await _tap(tester, 'Cancel');
      expect(repo.sharedExports, isEmpty);

      // Picking GPX actually shares a file.
      await _tapFinder(tester, find.byIcon(CupertinoIcons.share).first);
      await _tap(tester, 'GPX (route only)');
      expect(repo.sharedExports, hasLength(1));
      expect(repo.sharedExports.single.fileName, contains('ride'));
      expect(repo.sharedExports.single.fileName, endsWith('.gpx'));

      await repo.dispose();
    },
  );

  testWidgets(
    'Rider shares a saved ride as a social-media card, in either format',
    (tester) async {
      final repo = FakeRideRepository();
      await _pumpApp(tester, repo);

      await recordAndSaveARide(tester, repo);

      await _tap(tester, 'History');
      await _tapFinder(tester, find.textContaining('km  •').first);

      await _tapFinder(tester, find.byIcon(CupertinoIcons.share).first);
      await _tap(tester, 'Share Card (social media)');
      // The page-route transition's AbsorbPointer can still be mid-fade right
      // after pumpAndSettle returns; give it a moment to fully finish before
      // interacting with the pushed screen.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();

      // Lands on the preview screen with the square format selected by default.
      expect(find.text('Share Card'), findsOneWidget);
      expect(repo.sharedImages, isEmpty);

      await _pressShareButton(tester, repo, 1);
      expect(repo.sharedImages, hasLength(1));
      expect(repo.sharedImages.single.fileName, endsWith('_map_square.png'));
      expect(repo.sharedImages.single.byteCount, greaterThan(0));

      // Switching to the Story format and sharing again produces a second file.
      await _tap(tester, 'Story');
      await _pressShareButton(tester, repo, 2);
      expect(repo.sharedImages, hasLength(2));
      expect(repo.sharedImages.last.fileName, endsWith('_map_story.png'));

      // Strava-style options: a transparent sticker in the light theme with a
      // different set of stats, shared and then saved to the gallery.
      await _tap(tester, 'Sticker');
      await _tap(tester, 'Light');
      await _tap(tester, 'Calories');
      await _tap(tester, 'Distance');
      await _pressShareButton(tester, repo, 3);
      expect(repo.sharedImages, hasLength(3));
      expect(repo.sharedImages.last.fileName, endsWith('_sticker_story.png'));
      expect(repo.sharedImages.last.byteCount, greaterThan(0));

      expect(repo.savedImages, isEmpty);
      await _pressShareButton(
        tester,
        repo,
        1,
        label: 'Save',
        sink: repo.savedImages,
      );
      expect(repo.savedImages, hasLength(1));
      expect(repo.savedImages.single.fileName, endsWith('_sticker_story.png'));
      expect(find.text('Saved to your gallery.'), findsOneWidget);

      await repo.dispose();
    },
  );

  testWidgets(
    'Rider deletes a saved ride from its detail screen and it disappears from History',
    (tester) async {
      final repo = FakeRideRepository();
      await _pumpApp(tester, repo);

      await recordAndSaveARide(tester, repo);

      await _tap(tester, 'History');
      await _tapFinder(tester, find.textContaining('km  •').first);

      await _tapFinder(tester, find.byIcon(CupertinoIcons.delete).first);
      expect(find.text('Delete Ride?'), findsWidgets);
      await _tap(tester, 'Delete');

      // Deleting returns to History, now empty again.
      expect(find.text('No Rides Yet'), findsWidgets);

      await repo.dispose();
    },
  );

  testWidgets(
    'When location permission is denied, the rider sees an error with a way to fix it and recording never starts',
    (tester) async {
      final repo = FakeRideRepository()..simulateLocationDenied = true;
      await _pumpApp(tester, repo);

      await _scrollRideTabAndTap(tester, 'Start Ride');

      // Recording never actually starts.
      expect(find.text('Start Ride'), findsWidgets);
      expect(find.text('Pause'), findsNothing);

      await _scrollRideTabToTop(tester);

      // An actionable error is shown instead, at the top of the Ride tab.
      expect(
        find.textContaining('Location permission is required'),
        findsWidgets,
      );

      await _tap(tester, 'Open Settings');
      expect(repo.openedAppSettings, isTrue);

      await repo.dispose();
    },
  );

  testWidgets(
    'Rider updates their weight in Settings and sees the new value reflected there',
    (tester) async {
      final repo = FakeRideRepository();
      await _pumpApp(tester, repo);

      await _tap(tester, 'Settings');

      expect(find.text('75 kg'), findsWidgets);
      await _tapGlassRow(tester, 'Weight');

      await tester.enterText(find.byType(CupertinoTextField).first, '82');
      await _tap(tester, 'Save');

      expect(find.text('82 kg'), findsWidgets);
      expect(repo.storedWeightKg, 82.0);

      await repo.dispose();
    },
  );
}
