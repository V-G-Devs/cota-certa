import 'package:cota_certa/nucleo/erros.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../funcionalidades/convite/apoio_convite.dart';
import '../funcionalidades/convite/c03_test.dart'
    show abrirReserva, preencher, reservar;

const _bolaoPausado = 'Este bolão está pausado pela equipe do Cota Certa.';
const _organizadorPausado =
    'Sua conta de organizador está pausada pela equipe do Cota Certa. '
    'Responda pelo protocolo para pedir revisão.';

void main() {
  test('bolao_suspenso tem mensagem de bolão pausado', () {
    expect(mensagemDoCodigo('bolao_suspenso'), _bolaoPausado);
  });

  test('organizador_suspenso indica revisão pelo protocolo', () {
    final erro = erroDePostgrest(
      const PostgrestException(code: 'P0001', message: 'organizador_suspenso'),
    );
    expect(erro.codigo, 'organizador_suspenso');
    expect(erro.mensagem, _organizadorPausado);
  });

  testWidgets('C03 mostra a pausa e mantém o formulário de reserva', (t) async {
    final repo = ConviteFalso(
      resumo: resumoAberto(),
      erroReserva: erroDePostgrest(
        const PostgrestException(code: 'P0001', message: 'bolao_suspenso'),
      ),
    );
    await abrirReserva(t, repo);
    await preencher(t);
    await reservar(t);
    expect(find.text(_bolaoPausado), findsOneWidget);
    expect(find.byKey(const Key('c03-nome')), findsOneWidget);
  });
}
