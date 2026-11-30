import 'package:http/browser_client.dart';

BrowserClient createSessionClient() => BrowserClient()..withCredentials = true;
