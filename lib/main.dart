import 'package:material_ui/material_ui.dart';

import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final AppServices services = await AppServices.bootstrap();
  runApp(Ms10App(services: services));
}
