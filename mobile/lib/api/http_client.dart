// عميل HTTP مناسب لكل منصة: على الويب لازم fetch علشان البث يوصل أول بأول
export 'http_client_io.dart' if (dart.library.js_interop) 'http_client_web.dart';
