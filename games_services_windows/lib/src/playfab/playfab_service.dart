import '../windows_service.dart';

/// PlayFab backed service. Filled in by later tasks.
class PlayFabService extends WindowsService {
  PlayFabService({required this.titleId, required this.sessionTicket});

  final String titleId;
  final String sessionTicket;
}
