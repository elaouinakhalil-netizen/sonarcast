import 'package:flutter/foundation.dart';

enum AppTab { home, tides, map, library, community }

/// Lets any screen switch the bottom-navigation tab (e.g. map → forecast).
class ShellController extends ChangeNotifier {
  AppTab _tab = AppTab.home;

  AppTab get tab => _tab;

  void go(AppTab tab) {
    if (tab == _tab) return;
    _tab = tab;
    notifyListeners();
  }
}
