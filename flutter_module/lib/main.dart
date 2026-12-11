// Entry point. The app shell lives in app_shell.dart: it is imported so this
// library can start it, and re-exported so widget tests can keep importing
// package:hiyori_flutter/main.dart.
import 'package:material_ui/material_ui.dart';

import 'app_shell.dart';

export 'app_shell.dart';

void main() => runApp(const HiyoriApp());
