import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

BrowserClient createSessionClient() => BrowserClient()..withCredentials = true;

Future<void> restoreSession(http.Client _) async {}
