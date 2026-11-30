import 'package:http/http.dart' as http;

http.Client createSessionClient() => _SessionClient(http.Client());

class _SessionClient extends http.BaseClient {
  _SessionClient(this.client);

  final http.Client client;
  String? cookie;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (cookie case final value?) request.headers['Cookie'] = value;
    final response = await client.send(request);
    final session = response.headers['set-cookie']?.split(';').first;
    if (session != null && session.startsWith('online_shop_session=')) {
      cookie = session == 'online_shop_session=""' ? null : session;
    }
    return response;
  }

  @override
  void close() => client.close();
}
