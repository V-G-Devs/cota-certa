// Falsos do login: repositório de autenticação, captcha e repositório de conta.
import 'package:cota_certa/funcionalidades/auth/dados/autenticacao_repositorio.dart';
import 'package:cota_certa/funcionalidades/auth/dados/captcha.dart';
import 'package:cota_certa/funcionalidades/conta/dados/conta_repositorio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_teste.dart';

class RepoAuthFalso implements AutenticacaoRepositorio {
  RepoAuthFalso({this.erroNoEnvio, this.erroNaConfirmacao});
  Object? erroNoEnvio;
  Object? erroNaConfirmacao;
  final enviados = <(String, String, OtpChannel)>[];
  final confirmados = <(String, String)>[];
  int saidas = 0;

  @override
  Future<void> enviarCodigo({required String telefoneE164, required String captchaToken, OtpChannel canal = OtpChannel.sms}) async {
    enviados.add((telefoneE164, captchaToken, canal));
    final e = erroNoEnvio;
    if (e != null) throw e;
  }

  @override
  Future<Session?> confirmarCodigo({required String telefoneE164, required String codigo}) async {
    confirmados.add((telefoneE164, codigo));
    final e = erroNaConfirmacao;
    if (e != null) throw e;
    return sessaoDeTeste();
  }

  @override
  Future<void> sair() async => saidas++;
}

/// Captcha falso: [resolveCom] não nulo resolve logo depois de montar; [resolver] resolve na hora.
class CaptchaFalso implements Captcha {
  CaptchaFalso({this.resolveCom});
  final String? resolveCom;
  void Function(String)? _aoResolver;
  int reinicios = 0;

  void resolver(String token) => _aoResolver?.call(token);

  @override
  Widget construir({required void Function(String token) aoResolver, VoidCallback? aoExpirar}) {
    _aoResolver = aoResolver;
    final r = resolveCom;
    if (r != null) WidgetsBinding.instance.addPostFrameCallback((_) => aoResolver(r));
    return const SizedBox(key: Key('captcha'), height: 65, width: 300);
  }

  @override
  void reiniciar() => reinicios++;
}

/// ContaRepositorio que responde por nome de RPC (para documentos e recursos do login).
ContaRepositorio contaRepositorioFalso({bool whatsapp = false}) => ContaRepositorio((nome, params) async {
      switch (nome) {
        case 'ler_recursos_login':
          return {'otp_whatsapp': whatsapp};
        case 'ler_documentos_vigentes':
          return [
            {'tipo': 'termos_uso', 'versao': 1, 'titulo': 'Termos de uso', 'conteudo': 'Texto dos termos.', 'aceito': false},
            {
              'tipo': 'politica_privacidade',
              'versao': 1,
              'titulo': 'Política de privacidade',
              'conteudo': 'Texto da política.',
              'aceito': false,
            },
          ];
      }
      throw StateError('RPC inesperada no teste: $nome');
    });
