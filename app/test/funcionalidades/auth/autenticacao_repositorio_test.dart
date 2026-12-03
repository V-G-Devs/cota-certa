import 'dart:convert';
import 'dart:io';

import 'package:cota_certa/funcionalidades/auth/dados/autenticacao_repositorio.dart';
import 'package:cota_certa/funcionalidades/auth/dados/erros_auth.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Map<String, dynamic> _sessao() => {
      'access_token': 'token-de-teste',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
      'refresh_token': 'refresh-de-teste',
      'user': {
        'id': '00000000-0000-0000-0000-000000000001',
        'aud': 'authenticated',
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
        'created_at': '2026-12-01T00:00:00Z',
        'phone': '5569900000001',
      },
    };

void main() {
  test('Review Focus 3: sair sem internet remove a sessão local', () async {
    final auth = GoTrueClient(
      url: 'http://127.0.0.1:9/auth/v1',
      httpClient: MockClient((_) async => throw const SocketException('sem rede')),
    );
    await auth.setInitialSession(jsonEncode(_sessao()));
    expect(auth.currentSession, isNotNull);
    await AutenticacaoRepositorio(auth).sair();
    expect(auth.currentSession, isNull);
  });

  test('enviarCodigo manda telefone, captcha e canal; erro do GoTrue vira ErroApp', () async {
    late http.Request pedido;
    final auth = GoTrueClient(
      url: 'http://local/auth/v1',
      httpClient: MockClient((r) async {
        pedido = r;
        return http.Response(
          jsonEncode({'code': 429, 'error_code': 'over_sms_send_rate_limit', 'msg': 'you can only request this after 37 seconds.'}),
          429,
        );
      }),
    );
    await expectLater(
      AutenticacaoRepositorio(auth).enviarCodigo(telefoneE164: '+5569900000001', captchaToken: 'tok'),
      throwsA(isA<ErroLimiteEnvio>().having((e) => e.segundos, 'segundos', 37)),
    );
    final corpo = jsonDecode(pedido.body) as Map<String, dynamic>;
    expect(corpo['phone'], '+5569900000001');
    expect(corpo['channel'], 'sms');
    expect(corpo['gotrue_meta_security'], {'captcha_token': 'tok'});
  });

  test('confirmarCodigo com rede caída vira sem_conexao', () async {
    final auth = GoTrueClient(
      url: 'http://127.0.0.1:9/auth/v1',
      httpClient: MockClient((_) async => throw const SocketException('sem rede')),
    );
    await expectLater(
      AutenticacaoRepositorio(auth).confirmarCodigo(telefoneE164: '+5569900000001', codigo: '123456'),
      throwsA(isA<ErroApp>().having((e) => e.codigo, 'codigo', 'sem_conexao')),
    );
  });
}
