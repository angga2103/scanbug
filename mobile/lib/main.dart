import 'package:flutter/material.dart';

import 'data/repositories/scan_repository.dart';
import 'data/services/local_scanner_service.dart';
import 'data/services/remote_api_service.dart';
import 'data/services/storage_service.dart';
import 'ui/core/app_theme.dart';
import 'ui/features/scanner/view_models/scanner_view_model.dart';
import 'ui/features/scanner/views/scanner_shell_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final repository = ScanRepository(
    localService: LocalScannerService(),
    remoteService: RemoteApiService(),
    storageService: StorageService(),
  );
  final viewModel = ScannerViewModel(repository: repository);
  await viewModel.initialize();

  runApp(ScanbugProApp(viewModel: viewModel));
}

class ScanbugProApp extends StatelessWidget {
  const ScanbugProApp({super.key, required this.viewModel});

  final ScannerViewModel viewModel;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        return MaterialApp(
          title: 'Scanbug Pro v3.0',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: viewModel.settings.themeMode,
          home: ScannerShellView(viewModel: viewModel),
        );
      },
    );
  }
}
