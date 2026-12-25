/// The app's typeface.
///
/// Plus Jakarta Sans, bundled under `assets/fonts/` as four static instances
/// rather than the upstream variable font — pinned weights render identically
/// on every platform, where a `wght` axis does not.
///
/// Only 400/500/600/700 ship, which is every weight the UI asks for. Add a
/// heavier cut here and in `pubspec.yaml` together, or the engine silently
/// synthesises it from the nearest one.
class AppFonts {
  AppFonts._();

  static const String sans = 'Plus Jakarta Sans';
}
