import 'package:cota_certa/funcionalidades/auth/dados/erros_auth.dart';
import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('limite de envio traz os segundos', () {
    final e = traduzirErroAuth(const AuthException(
      'For security purposes, you can only request this after 42 seconds.',
      statusCode: '429',
      code: 'over_sms_send_rate_limit',
    ));
    expect(e, isA<ErroLimiteEnvio>().having((x) => x.segundos, 'segundos', 42));
    expect(e.codigo, 'otp_limite_envio');
    expect(traduzirErroAuth(const AuthException('x', code: 'otp_expired')).codigo,
        'codigo_invalido_ou_expirado');
    expect(traduzirErroAuth(const AuthException('x', code: 'captcha_failed')).codigo,
        'captcha_recusado');
  });

  test('limite de envio sem os segundos na mensagem usa 60', () {
    final e = traduzirErroAuth(
        const AuthException('Too many', code: 'over_sms_send_rate_limit'));
    expect((e as ErroLimiteEnvio).segundos, 60);
  });

  test('demais códigos do GoTrue', () {
    String c(String code) => traduzirErroAuth(AuthException('x', code: code)).codigo;
    expect(c('over_request_rate_limit'), 'tentativas_excedidas');
    expect(c('sms_send_failed'), 'falha_envio_sms');
    expect(c('validation_failed'), 'telefone_invalido');
    expect(c('qualquer_outro'), 'erro_login');
  });

  test('falha de rede vira sem_conexao', () {
    expect(traduzirErroAuth(AuthRetryableFetchException(message: 'rede')).codigo, 'sem_conexao');
  });

  test('mensagens em pt-BR vêm do catálogo', () {
    final e = traduzirErroAuth(const AuthException('x', code: 'otp_expired'));
    expect(e.mensagem, 'Código errado ou vencido. Confira ou peça outro.');
    expect(mensagemDoCodigo('captcha_recusado'), 'Confirme que você não é um robô e tente de novo.');
  });
}
