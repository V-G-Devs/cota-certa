import 'package:cota_certa/funcionalidades/inicio/estado/meus_boloes.dart';
import 'package:cota_certa/funcionalidades/pagamentos/estado/pagamentos_providers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../apoio/app_teste.dart';

BolaoResumo _bolao({String estado = 'aberto', String papel = 'participante'}) => BolaoResumo(
      bolaoId: 'b1',
      nome: 'Bolão da Firma 2026',
      estado: estado,
      papel: papel,
      concursoNome: 'Mega da Virada 2026',
      sorteioPrevistoEm: DateTime.utc(2027, 1, 1, 2),
    );

/// PGX-462: o participante acha o caminho de volta para pagar e para sugerir números.
void main() {
  testWidgets('reserva pendente mostra Pagar minha cota, que abre o Pix da reserva', (t) async {
    final c = await montarApp(
      t,
      overrides: [
        ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
        meusBoloesProvider.overrideWith((ref) async => [_bolao()]),
        minhaReservaPendenteProvider.overrideWith((ref, bolaoId) async => 'r9'),
      ],
      local: '/bilhetes',
    );
    await t.pumpAndSettle();

    expect(find.text('Sugerir números'), findsOneWidget);
    await t.tap(find.text('Pagar minha cota'));
    await t.pumpAndSettle();
    expect(rotaAtual(c), '/bolao/b1/pix/r9');
  });

  testWidgets('sem reserva pendente e bolão fechado, sem Pagar nem Sugerir', (t) async {
    await montarApp(
      t,
      overrides: [
        ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
        meusBoloesProvider.overrideWith((ref) async => [_bolao(estado: 'fechado')]),
        minhaReservaPendenteProvider.overrideWith((ref, bolaoId) async => null),
      ],
      local: '/bilhetes',
    );
    await t.pumpAndSettle();

    expect(find.text('Pagar minha cota'), findsNothing);
    expect(find.text('Sugerir números'), findsNothing);
    expect(find.text('Ver bolão'), findsOneWidget);
  });
}
