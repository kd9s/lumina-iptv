import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/services/local_storage_service.dart';

final localStorageProvider = Provider<LocalStorageService>((ref) {
  throw UnimplementedError('localStorageProvider must be overridden in main()');
});
