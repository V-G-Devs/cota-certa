import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'notificacao_navegador_indisponivel.dart'
    if (dart.library.js_interop) 'notificacao_navegador_web.dart';

/// Chave pública VAPID fornecida no build por `--dart-define=VAPID_PUBLIC_KEY=...` (D-11).
/// Nenhuma chave é escrita no código.
const String vapidPublicKeyBuild = String.fromEnvironment('VAPID_PUBLIC_KEY');

/// Provider da chave pública VAPID (sobrescritível em testes).
final vapidChavePublicaProvider = Provider<String>((ref) => vapidPublicKeyBuild);

/// Converte a chave pública VAPID em Base64URL (com ou sem padding `=`) para bytes.
Uint8List decodificarChaveVapidBase64Url(String chave) {
  final limpa = chave.trim();
  if (limpa.isEmpty) return Uint8List(0);
  final normalizada = base64Url.normalize(limpa);
  return Uint8List.fromList(base64Url.decode(normalizada));
}

/// Interface de notificações Web Push do navegador (F14.8).
abstract interface class NotificacaoNavegador {
  bool get suportado;
  bool get ehIos;
  bool get naTelaInicial;
  Future<String> permissao();
  Future<Map<String, dynamic>?> pedirEAssinar(String vapidChavePublica);
  Future<String?> endpointAtual();
}

final notificacaoNavegadorProvider = Provider<NotificacaoNavegador>(
  (ref) => criarNotificacaoNavegador(),
);
