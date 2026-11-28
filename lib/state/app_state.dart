import 'package:flutter/foundation.dart';

import '../services/system_service.dart';

class AppState extends ChangeNotifier {
  SystemInfo? info;
  String? loadError;
  bool loading = true;

  int startMenuVersion = 0;
  int startupVersion = 0;

  bool get isAdmin => info?.isAdmin ?? false;

  Future<void> initialize() async {
    loading = true;
    notifyListeners();
    try {
      info = await SystemService.load();
      loadError = null;
    } catch (error) {
      loadError = error.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  void notifyStartMenuChanged() {
    startMenuVersion++;
    notifyListeners();
  }

  void notifyStartupChanged() {
    startupVersion++;
    notifyListeners();
  }
}
