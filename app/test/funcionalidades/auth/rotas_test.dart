// Integração do redirecionamento com o go_router real (rotasProvider + sessão + conta).
import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../apoio/app_teste.dart';

void main() {
  testWidgets('PGX-415: push atualiza o endereço do navegador', (t) async {
    final c = await montarApp(
      t,
      overrides: overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      local: '/perfil',
    );
    await t.pumpAndSettle();
    final rotas = c.read(rotasProvider);
    rotas.push('/conta/termos?modo=leitura');
    await t.pumpAndSettle();
    expect(rotas.routeInformationProvider.value.uri.toString(), '/conta/termos?modo=leitura');
  });

  testWidgets('sem sessão, rota protegida vai para /entrar com o destino', (t) async {
    final c = await montarApp(t, overrides: overridesDeConta(), local: '/inicio');
    expect(rotaAtual(c), '/entrar?redirectTo=%2Finicio');
  });

  testWidgets('com sessão e sem nenhum aceite vai para X03 guardando o destino', (t) async {
    final c = await montarApp(
      t,
      overrides: overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste(jaAceitou: false, aceitesPendentes: true)),
      local: '/inicio',
    );
    await t.pump();
    expect(rotaAtual(c), '/conta/termos?redirectTo=%2Finicio');
  });

  testWidgets('com sessão e aceite em dia fica em /inicio', (t) async {
    final c = await montarApp(
      t,
      overrides: overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      local: '/inicio',
    );
    await t.pump();
    expect(rotaAtual(c), '/inicio');
  });

  testWidgets('logado em /entrar segue para o redirectTo seguro', (t) async {
    final c = await montarApp(
      t,
      overrides: overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      local: '/entrar?redirectTo=%2Fperfil',
    );
    await t.pump();
    expect(rotaAtual(c), '/perfil');
  });

  testWidgets('sair (sessão some) numa rota protegida volta para /entrar', (t) async {
    final c = await montarApp(
      t,
      overrides: overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
      local: '/perfil',
    );
    await t.pump();
    expect(rotaAtual(c), '/perfil');
    (c.read(sessaoProvider.notifier) as SessaoFixa).trocar(null);
    await t.pump();
    await t.pump();
    expect(rotaAtual(c), '/entrar?redirectTo=%2Fperfil');
  });

  testWidgets('exclusão de conta é pública', (t) async {
    final c = await montarApp(t, overrides: overridesDeConta(), local: '/privacidade/excluir-conta');
    expect(rotaAtual(c), '/privacidade/excluir-conta');
  });
}
