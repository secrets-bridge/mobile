import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router.dart';
import 'core/theme/theme.dart';

void main() {
  runApp(
    // Providers don't retry on failure: a failed api call shows its
    // error and the user decides when to try again.
    ProviderScope(retry: (_, _) => null, child: const SecretsBridgeApp()),
  );
}

class SecretsBridgeApp extends ConsumerWidget {
  const SecretsBridgeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'Secrets Bridge',
    debugShowCheckedModeBanner: false,
    theme: sbTheme(Brightness.light),
    darkTheme: sbTheme(Brightness.dark),
    routerConfig: ref.watch(routerProvider),
  );
}
