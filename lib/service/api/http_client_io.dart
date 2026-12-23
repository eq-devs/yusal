import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// One connection to the server, kept open between calls for a minute
/// instead of Dart's 15 seconds: opening a new one costs a round trip and
/// a TLS handshake, about half a second from Kazakhstan, and the server
/// (nginx) keeps it for 75 seconds.
http.Client keptClient() =>
    IOClient(HttpClient()..idleTimeout = const Duration(seconds: 60));
