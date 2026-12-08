import 'package:cota_certa/funcionalidades/fechamento/dados/devolucoes_repositorio.dart';
import 'package:cota_certa/funcionalidades/fechamento/estado/fechamento_providers.dart';
import 'package:cota_certa/funcionalidades/inicio/dados/inicio_repositorio.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../apoio/app_teste.dart';
import '../inicio/inicio_tela_test.dart' show RepoInicioFalso;
import '../pagamentos/apoio_pagamentos.dart' as pagamentos;

const _origens = {
  'devolucao_fora_do_jogo': 'Ficou de fora no fechamento',
  'verificacao': 'Pix achado na verificação',
  'devolucao_cancelamento': 'Cancelamento',
  'devolucao_jogo_nao_registrado': 'Jogos não registrados',
  'desistencia': 'Desistência',
};

Map<String, dynamic> _ajuste(
  String tipo, {
  required int numero,
  String? perfil,
}) => {
  'ajuste_id': 'ajuste-$numero',
  'cota_numero': numero,
  'titular_id': perfil,
  'titular_nome_curto': numero == 1 ? 'Bruno' : 'Outra pessoa',
  'tipo': tipo,
  'valor_devido_ct': 3000,
  'valor_devolvido_ct': 1000,
  'estado': 'parcial',
};

List<Override> _overrides(String papel, List<Map<String, dynamic>> lista) {
  return [
    ...overridesDeConta(sessao: sessaoDeTeste(), conta: contaDeTeste()),
    inicioRepositorioProvider.overrideWithValue(
      RepoInicioFalso([
        [
          BolaoResumo(
            bolaoId: 'b1',
            nome: 'Bolão da Firma',
            concursoNome: 'Mega da Virada 2026',
            estado: 'encerrado',
            papel: papel,
            sorteioPrevistoEm: DateTime.utc(2026, 12, 31),
          ),
        ],
      ]),
    ),
    devolucoesRepositorioProvider.overrideWithValue(
      DevolucoesRepositorio((nome, params) async {
        expect(nome, 'ler_devolucoes');
        expect(params, {'p_bolao_id': 'b1'});
        return lista;
      }, pagamentos.RepoFalso()),
    ),
  ];
}

void main() {
  testWidgets('X15 agrupa as cinco origens e mostra os totais', (t) async {
    final lista = _origens.keys.indexed
        .map((item) => _ajuste(item.$2, numero: item.$1 + 1))
        .toList();
    await montarApp(
      t,
      overrides: _overrides('organizador', lista),
      local: '/bolao/b1/devolucoes',
    );
    await t.pumpAndSettle();
    expect(
      find.text('Total devido R\$ 150,00 · devolvido R\$ 50,00'),
      findsOneWidget,
    );
    for (final origem in _origens.values) {
      expect(find.text(origem), findsOneWidget);
    }
  });

  testWidgets('titular vê as próprias parcelas em X15 sem registrar', (
    t,
  ) async {
    await montarApp(
      t,
      overrides: _overrides('participante', [
        _ajuste('desistencia', numero: 1, perfil: contaDeTeste().perfilId),
        _ajuste('verificacao', numero: 27, perfil: 'outro'),
      ]),
      local: '/bolao/b1/devolucoes',
    );
    await t.pumpAndSettle();
    expect(find.text('Desistência'), findsOneWidget);
    expect(find.textContaining('Pix achado'), findsNothing);
    expect(find.text('Outra pessoa'), findsNothing);
    expect(find.text('Registrar devolução'), findsNothing);
  });

  testWidgets(
    'carteira mostra Sua devolução com parcelas próprias mesmo para quem organiza',
    (t) async {
      await montarApp(
        t,
        overrides: _overrides('organizador', [
          _ajuste('desistencia', numero: 1, perfil: contaDeTeste().perfilId),
          _ajuste('verificacao', numero: 27, perfil: 'outro'),
          _ajuste('devolucao_cancelamento', numero: 28),
        ]),
        local: '/bilhetes',
      );
      await t.pumpAndSettle();
      expect(find.text('Sua devolução'), findsOneWidget);
      expect(find.textContaining('Cota 1'), findsOneWidget);
      expect(find.textContaining('R\$ 30,00'), findsWidgets);
      expect(find.textContaining('Cota 27'), findsNothing);
      expect(find.textContaining('Cota 28'), findsNothing);
      expect(find.text('Outra pessoa'), findsNothing);
    },
  );

  testWidgets('PGX-457: depois da devolução parcial, o campo vem com o saldo e o cartão mostra o que falta', (t) async {
    final pag = pagamentos.RepoFalso();
    int devolvido() => pag.chamadas
        .where((c) => c.startsWith('devolver:'))
        .fold(0, (s, c) => s + int.parse(c.split(':').last));
    await montarApp(
      t,
      overrides: [
        ..._overrides('organizador', const []).take(3),
        devolucoesRepositorioProvider.overrideWithValue(
          DevolucoesRepositorio(
            (nome, params) async => [
              {
                ..._ajuste('desistencia', numero: 1),
                'valor_devido_ct': 2500,
                'valor_devolvido_ct': devolvido(),
                'estado': devolvido() == 0 ? 'pendente' : 'parcial',
              },
            ],
            pag,
          ),
        ),
      ],
      local: '/bolao/b1/devolucoes',
    );
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '25,00');
    await t.enterText(find.byType(TextField), '10,00');
    await t.tap(find.text('Registrar devolução'));
    await t.pumpAndSettle();
    expect(devolvido(), 1000);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, '15,00');
    expect(find.textContaining('Falta R\$ 15,00'), findsOneWidget);
  });
}
