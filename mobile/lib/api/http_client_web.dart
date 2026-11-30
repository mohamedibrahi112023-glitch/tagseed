import 'package:fetch_client/fetch_client.dart';
import 'package:http/http.dart' as http;

// BrowserClient بيستنى الرد كله قبل ما يرجّعه، فالبث مش بيظهر. FetchClient بيقرأ أول بأول.
http.Client makeClient() => FetchClient(mode: RequestMode.cors);
