import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Número de compilación de esta APK (lo pone la publicación con
/// `--dart-define=BUILD=<n>`; 0 en las compilaciones locales).
const appBuild = int.fromEnvironment('BUILD');

/// Una APK más nueva publicada junto a la web.
class AppUpdate {
  const AppUpdate({required this.build, required this.url});

  final int build;

  /// Dónde descargarla. Android la instala encima de la actual (misma firma y
  /// número mayor), sin perder los datos.
  final Uri url;
}

typedef UpdateChecker = Future<AppUpdate?> Function();

/// Revisa `apk.json`, que la publicación deja junto a la APK:
/// `{"build": 42, "apk": "letras.apk"}`.
///
/// Solo en Android con una APK publicada; en la web no hace falta (siempre se
/// carga la última versión). Cualquier problema (sin conexión, archivo
/// distinto) se ignora: el aviso es una ayuda, no un requisito.
Future<AppUpdate?> checkApkUpdate({
  required String webUrl,
  int currentBuild = appBuild,
  bool? isAndroid,
  http.Client? client,
}) async {
  final android = isAndroid ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);
  if (!android || currentBuild == 0 || webUrl.isEmpty) return null;
  final base = Uri.parse(webUrl.endsWith('/') ? webUrl : '$webUrl/');
  final c = client ?? http.Client();
  try {
    // El parámetro evita que una caché entregue un apk.json viejo.
    final res = await c
        .get(base.resolve('apk.json').replace(queryParameters: {'t': '${DateTime.now().millisecondsSinceEpoch}'}))
        .timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    final json = jsonDecode(res.body);
    if (json is! Map) return null;
    final build = (json['build'] as num?)?.toInt();
    if (build == null || build <= currentBuild) return null;
    return AppUpdate(build: build, url: base.resolve(json['apk'] as String? ?? 'letras.apk'));
  } catch (_) {
    return null;
  } finally {
    if (client == null) c.close();
  }
}
