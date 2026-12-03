import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../nucleo/erros.dart';

/// Limite de envio do código por número (D-13.19): a tela mostra a contagem regressiva.
class ErroLimiteEnvio extends ErroApp {
  final int segundos;
  ErroLimiteEnvio(this.segundos) : super('otp_limite_envio', mensagemDoCodigo('otp_limite_envio'));
}

ErroApp _erro(String codigo) => ErroApp(codigo, mensagemDoCodigo(codigo));

/// Traduz os códigos do GoTrue (F03.1) para o catálogo do app.
ErroApp traduzirErroAuth(AuthException e) {
  if (e is AuthRetryableFetchException) return _erro('sem_conexao');
  switch (e.code) {
    case 'captcha_failed':
      return _erro('captcha_recusado');
    case 'over_sms_send_rate_limit':
      final s = RegExp(r'after (\d+) seconds?').firstMatch(e.message)?.group(1);
      return ErroLimiteEnvio(int.tryParse(s ?? '') ?? 60);
    case 'otp_expired':
      return _erro('codigo_invalido_ou_expirado');
    case 'over_request_rate_limit':
      return _erro('tentativas_excedidas');
    case 'sms_send_failed':
      return _erro('falha_envio_sms');
    case 'validation_failed':
      return _erro('telefone_invalido');
    default:
      return _erro('erro_login');
  }
}
