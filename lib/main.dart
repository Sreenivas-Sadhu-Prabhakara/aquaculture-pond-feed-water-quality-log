import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'data/pond_repository.dart';
import 'data/pond_store.dart';
import 'ui/app_scope.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // If the phone will not hand over storage, the app still opens and says
  // that nothing can be kept, rather than refusing to start.
  PondRepository repository;
  try {
    repository = PondRepository(await SharedPreferences.getInstance());
  } on Exception {
    repository = PondRepository.unavailable();
  }
  runApp(PondLogApp(store: PondStore(repository)));
}

class PondLogApp extends StatelessWidget {
  const PondLogApp({required this.store, super.key});

  final PondStore store;

  @override
  Widget build(BuildContext context) {
    return PondScope(
      notifier: store,
      child: MaterialApp(
        title: 'Pond log',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        home: const HomeScreen(),
      ),
    );
  }
}
