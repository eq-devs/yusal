import 'package:http/http.dart' as http;

/// The browser keeps its own connections; elsewhere see `http_client_io.dart`.
http.Client keptClient() => http.Client();
