import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter/services.dart' show rootBundle;

import '../game/game.dart';
import '../online/backend.dart';
import '../online/host_session.dart';
import 'app_update.dart';

/// Lo que comparten todas las pantallas: el servidor y lo que se recuerda en
/// el dispositivo (último nombre usado, partida en curso del líder).
class AppServices {
  AppServices({
    required this.backend,
    required this.prefs,
    Random? random,
    DictionaryLoader? dictionary,
    UpdateChecker? updateCheck,
  })  : random = random ?? Random.secure(),
        dictionary = dictionary ?? loadAssetDictionary,
        updateCheck = updateCheck ?? (() => checkApkUpdate(webUrl: webUrl));

  /// ¿Hay una APK más nueva? (En las pruebas se reemplaza.)
  final UpdateChecker updateCheck;

  /// Diccionario del modo Escrito (en las pruebas se reemplaza).
  final DictionaryLoader dictionary;

  /// Carga `assets/dictionary/es.txt` (~5 MB). En la web se descarga recién
  /// aquí, solo en el celular del líder y solo en el modo Escrito.
  static Future<bool Function(String)> loadAssetDictionary() async {
    final list = WordList(await rootBundle.loadString('assets/dictionary/es.txt'));
    return list.contains;
  }

  final GameBackend backend;
  final SharedPreferences prefs;

  /// Azar para códigos y mazos (fijo en las pruebas).
  final Random random;

  /// Dirección pública de la versión web. Se completa al publicarla (paso 5).
  static const webUrl = String.fromEnvironment('WEB_URL', defaultValue: '');

  static const _leaderCode = 'leaderCode';
  static const _leaderName = 'leaderName';
  static const _hostedCodes = 'hostedCodes';
  static const _playerName = 'playerName';

  String? get leaderCode => prefs.getString(_leaderCode);
  set leaderCode(String? code) =>
      code == null ? prefs.remove(_leaderCode) : prefs.setString(_leaderCode, code);

  /// Partidas creadas en este celular que pueden seguir en el servidor.
  List<String> get hostedCodes => prefs.getStringList(_hostedCodes) ?? const [];

  /// Anota una partida recién creada, para poder borrarla aunque el líder
  /// salga sin cerrarla.
  Future<void> rememberHosted(String code) =>
      prefs.setStringList(_hostedCodes, {...hostedCodes, code}.toList());

  /// Borra del servidor las partidas de este celular que ya no se pueden
  /// retomar: todas menos la de [leaderCode]. Lo que falle (sin conexión)
  /// se reintenta la próxima vez.
  Future<void> cleanUpHostedGames() async {
    final keep = leaderCode;
    final stale = hostedCodes.where((c) => c != keep).toList();
    if (stale.isEmpty) return;
    final done = await HostSession.deleteAbandoned(backend, stale);
    // Se relee la lista: mientras tanto pudo crearse otra partida.
    await prefs.setStringList(_hostedCodes, hostedCodes.where((c) => !done.contains(c)).toList());
  }

  static const _leaderConfig = 'leaderConfig';

  /// Reglas de la última partida que empezó este líder (para no volver a
  /// configurarlas cada vez). `null` si no hay o no se pueden leer.
  GameConfig? get lastConfig {
    final raw = prefs.getString(_leaderConfig);
    if (raw == null) return null;
    try {
      return GameConfig.fromJson(jsonDecode(raw) as Map);
    } catch (_) {
      return null; // guardada por una versión distinta: se usa la de siempre
    }
  }

  set lastConfig(GameConfig? c) =>
      c == null ? prefs.remove(_leaderConfig) : prefs.setString(_leaderConfig, jsonEncode(c.toJson()));

  String get lastLeaderName => prefs.getString(_leaderName) ?? '';
  set lastLeaderName(String v) => prefs.setString(_leaderName, v);

  String get lastPlayerName => prefs.getString(_playerName) ?? '';
  set lastPlayerName(String v) => prefs.setString(_playerName, v);

  /// En web, el código que venga en el enlace (`?code=ABCD`).
  static String? get codeFromLink {
    if (!kIsWeb) return null;
    final code = Uri.base.queryParameters['code'];
    return code == null ? null : GameCodes.normalize(code);
  }

  /// Enlace para unirse a una partida.
  static String joinLink(String code) {
    final base = kIsWeb ? Uri.base.replace(query: '', fragment: '').toString() : webUrl;
    if (base.isEmpty) return '';
    final clean = base.endsWith('?') ? base.substring(0, base.length - 1) : base;
    return '$clean?code=$code';
  }

  static String get appLink =>
      kIsWeb ? Uri.base.replace(query: '', fragment: '').toString().replaceAll('?', '') : webUrl;

  static Future<void> share(BuildContext context, String text) async {
    try {
      await SharePlus.instance.share(ShareParams(text: text, title: 'LETRAS'));
    } catch (_) {
      // Sin hoja de compartir (algunos navegadores de escritorio): se muestra.
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Compartir'),
            content: SelectableText(text),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
          ),
        );
      }
    }
  }
}

/// Avisa a las pantallas cuando vuelven a quedar visibles.
final routeObserver = RouteObserver<ModalRoute<void>>();

/// Da acceso a [AppServices] desde cualquier pantalla.
class Services extends InheritedWidget {
  const Services({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<Services>()!.services;

  @override
  bool updateShouldNotify(Services oldWidget) => services != oldWidget.services;
}
