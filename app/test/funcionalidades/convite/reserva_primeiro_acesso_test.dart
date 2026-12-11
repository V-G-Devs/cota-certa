// PGX-488: quem entra pela primeira vez passa pelos termos e não pode perder a reserva preenchida.
import 'dart:async';

import 'package:cota_certa/funcionalidades/auth/estado/sessao.dart';
import 'package:cota_certa/funcionalidades/avisos/navegador/instalacao_web.dart';
import 'package:cota_certa/funcionalidades/conta/estado/minha_conta.dart';
import 'package:cota_certa/funcionalidades/convite/dados/convite_repositorio.dart';
import 'package:cota_certa/funcionalidades/convite/estado/reserva_pendente_provider.dart';
import 'package:cota_certa/nucleo/relogio.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';
import '../../apoio/auth_falsos.dart';
import '../avisos/convite_tela_inicial_test.dart';
import 'apoio_convite.dart';

void main() {
  // No Web real, o evento de login do Supabase faz C03 montar logo depois do código, antes dos
  // termos (logs do ensaio em 11/12: verify e reservar_cotas 400 no mesmo segundo).
  testWidgets('PGX-488: com aceite pendente C03 guarda o pedido e só envia depois dos termos', (t) async {
    t.view.physicalSize = const Size(1080, 2600);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final convite = ConviteFalso(resumo: resumoAberto());
    final banco = ContaFalsa(nome: 'Participante Dois');
    const pedido = PedidoReserva(
      codigo: 'FIRMA7KQ2',
      quantidade: 3,
      nome: 'Participante Dois',
      divididaCom: 'Amigo',
      declarou18: true,
      versaoCombinados: 1,
      chave: 'chave-da-tela',
    );
    final c = await montarApp(
      t,
      overrides: [
        sessaoProvider.overrideWith(() => SessaoFixa(sessaoDeTeste())),
        contaRepositorioProvider.overrideWithValue(banco.repositorio),
        conviteRepositorioProvider.overrideWithValue(convite),
        agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 26, 13)),
        instalacaoWebProvider.overrideWithValue(InstalacaoFalsa()),
        reservaPendenteProvider.overrideWith(() => ReservaPendenteNotifier(inicial: pedido)),
      ],
      local: '/b/FIRMA7KQ2/reservar',
    );
    await t.pumpAndSettle();
    expect(convite.chamadas.where((x) => x.startsWith('reservar')), isEmpty, reason: 'o servidor recusaria');
    expect(c.read(reservaPendenteProvider), isNotNull, reason: 'o pedido fica guardado para depois dos termos');

    // Aceite gravado (X03): a conta recarrega e o mesmo pedido segue uma vez.
    banco
      ..jaAceitou = true
      ..aceitesPendentes = false;
    c.invalidate(minhaContaProvider);
    await t.pumpAndSettle();
    expect(convite.chamadas.where((x) => x.startsWith('reservar')), ['reservar:3:chave-da-tela']);
    expect(c.read(reservaPendenteProvider), isNull);
  });

  testWidgets('PGX-488: login novo, termos e volta enviam a reserva preenchida uma vez', (t) async {
    t.view.physicalSize = const Size(1080, 2600);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    final convite = ConviteFalso(resumo: resumoAberto());
    final banco = ContaFalsa(nome: null);
    final c = await montarApp(
      t,
      overrides: [
        sessaoProvider.overrideWith(() => SessaoFixa(null)),
        contaRepositorioProvider.overrideWithValue(banco.repositorio),
        autenticacaoRepositorioProvider.overrideWithValue(RepoAuthFalso()),
        conviteRepositorioProvider.overrideWithValue(convite),
        agoraProvider.overrideWithValue(() => DateTime.utc(2026, 12, 26, 13)),
        instalacaoWebProvider.overrideWithValue(InstalacaoFalsa()),
      ],
      local: '/b/FIRMA7KQ2/reservar',
    );
    await t.pumpAndSettle();

    // C03 sem login: 3 cotas, dividida, 18+ e combinados.
    await t.tap(find.byKey(const Key('c03-mais')));
    await t.tap(find.byKey(const Key('c03-mais')));
    await t.enterText(find.byKey(const Key('c03-nome')), 'Participante Dois');
    await t.tap(find.byKey(const Key('c03-dividida')));
    await t.pump();
    await t.enterText(find.byKey(const Key('c03-parceiro')), 'Amigo');
    await t.tap(find.byKey(const Key('c03-18')));
    await t.tap(find.byKey(const Key('c03-aceite')));
    await t.ensureVisible(find.text('Reservar e ver o Pix'));
    await t.tap(find.text('Reservar e ver o Pix'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/entrar?redirectTo=%2Fb%2FFIRMA7KQ2%2Freservar');

    // A04: código do número novo.
    c.read(fluxoLoginProvider.notifier).iniciar(
          const FluxoLogin(telefoneE164: '+5511900000003', redirectTo: '/b/FIRMA7KQ2/reservar'),
        );
    // Como A03: push, com /entrar?redirectTo=... embaixo.
    unawaited(c.read(rotasProvider).push('/entrar/codigo'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('campo-codigo')), '111111');
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/conta/termos?redirectTo=%2Fb%2FFIRMA7KQ2%2Freservar');
    expect(convite.chamadas.where((x) => x.startsWith('reservar')), isEmpty, reason: 'sem aceite ainda');

    // X03: nome, 18+ e aceite.
    await t.enterText(find.byKey(const Key('campo-nome')), 'Participante Dois');
    await t.tap(find.text('Tenho 18 anos ou mais'));
    await t.tap(find.text('Li e aceito os Termos de uso e a Política de privacidade'));
    await t.pump();
    await t.ensureVisible(find.text('Aceitar e continuar'));
    await t.tap(find.text('Aceitar e continuar'));
    await t.pumpAndSettle();

    expect(rotaAtual(c), '/b/FIRMA7KQ2/reservar');
    final reservas = convite.chamadas.where((x) => x.startsWith('reservar')).toList();
    expect(reservas, hasLength(1));
    expect(reservas.single, startsWith('reservar:3:'));
    expect(find.text('Cotas reservadas'), findsOneWidget);
  });
}
