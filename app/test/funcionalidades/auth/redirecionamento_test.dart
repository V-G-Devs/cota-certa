import 'package:cota_certa/funcionalidades/auth/estado/redirecionamento.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sem sessão em rota protegida vai para /entrar com redirectTo', () {
    expect(
      decidirRedirecionamento(
          destino: Uri.parse('/bolao/abc/meu-premio'), logado: false, nuncaAceitou: null),
      '/entrar?redirectTo=%2Fbolao%2Fabc%2Fmeu-premio',
    );
  });
  test('rotas públicas passam sem sessão', () {
    for (final r in ['/b/FIRMA26', '/v/K7Q2', '/verificar', '/privacidade/excluir-conta', '/onboarding', '/', '/entrar', '/entrar/codigo']) {
      expect(decidirRedirecionamento(destino: Uri.parse(r), logado: false, nuncaAceitou: null), isNull,
          reason: r);
    }
  });
  test('logado em /entrar volta ao destino seguro', () {
    expect(
      decidirRedirecionamento(
          destino: Uri.parse('/entrar?redirectTo=%2Fbolao%2Fabc'), logado: true, nuncaAceitou: false),
      '/bolao/abc',
    );
    expect(
      decidirRedirecionamento(
          destino: Uri.parse('/entrar?reautenticar=1&redirectTo=%2Fprivacidade%2Fexcluir-conta'),
          logado: true,
          nuncaAceitou: false),
      isNull,
    );
    expect(decidirRedirecionamento(destino: Uri.parse('/entrar/codigo'), logado: true, nuncaAceitou: false),
        '/inicio');
  });
  test('nunca aceitou os termos vai para X03, mas pode ver perfil e privacidade', () {
    expect(decidirRedirecionamento(destino: Uri.parse('/inicio'), logado: true, nuncaAceitou: true),
        '/conta/termos?redirectTo=%2Finicio');
    expect(decidirRedirecionamento(destino: Uri.parse('/perfil'), logado: true, nuncaAceitou: true), isNull);
    expect(
        decidirRedirecionamento(
            destino: Uri.parse('/privacidade/excluir-conta'), logado: true, nuncaAceitou: true),
        isNull);
    expect(
        decidirRedirecionamento(
            destino: Uri.parse('/conta/termos?redirectTo=%2Finicio'), logado: true, nuncaAceitou: true),
        isNull);
  });
  test('conta carregando não redireciona por aceite', () {
    expect(decidirRedirecionamento(destino: Uri.parse('/inicio'), logado: true, nuncaAceitou: null), isNull);
  });
  test('destino com consulta é preservado no redirectTo', () {
    expect(
      decidirRedirecionamento(destino: Uri.parse('/bolao/abc?aba=pix'), logado: false, nuncaAceitou: null),
      '/entrar?redirectTo=%2Fbolao%2Fabc%3Faba%3Dpix',
    );
  });
  // Review Focus 1: redirecionamento aberto.
  test('redirectTo externo é descartado', () {
    expect(destinoSeguro('https://golpe.com'), '/inicio');
    expect(destinoSeguro('//golpe.com'), '/inicio');
    expect(destinoSeguro('/entrar/codigo'), '/inicio');
    expect(destinoSeguro('/bolao/abc'), '/bolao/abc');
  });
  test('Review Focus 1: variações de redirecionamento aberto', () {
    for (final r in [
      null, '', 'golpe.com', 'javascript:alert(1)', r'/\golpe.com', '/\\/golpe.com', '///golpe.com',
      ' //golpe.com', 'http:/golpe.com', '/entrar', '/entrar?redirectTo=/x', '\t/x', '/x\n',
    ]) {
      expect(destinoSeguro(r), '/inicio', reason: '$r');
    }
    expect(destinoSeguro('/bolao/abc?aba=pix'), '/bolao/abc?aba=pix');
    expect(destinoSeguro('/entrada-livre'), '/entrada-livre');
    expect(
      decidirRedirecionamento(
          destino: Uri.parse('/entrar?redirectTo=${Uri.encodeComponent('https://golpe.com')}'),
          logado: true,
          nuncaAceitou: false),
      '/inicio',
    );
  });
  test('ehRotaPublica', () {
    expect(ehRotaPublica('/b/X'), isTrue);
    expect(ehRotaPublica('/bilhetes'), isFalse);
    expect(ehRotaPublica('/inicio'), isFalse);
  });
}
