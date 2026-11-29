import '../data/models/media_info.dart';

/// Web builds keep YouTube on the server: browsers block cross-origin
/// access to YouTube's API and stream hosts, so on-device resolution
/// only exists on the VM (Android/iOS) builds.
Future<MediaInfo?> resolveYouTubeOnDevice(String url) async => null;
