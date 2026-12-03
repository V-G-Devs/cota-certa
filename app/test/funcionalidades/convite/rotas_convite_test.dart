// go_router: /b/:codigo e /b/:codigo/reservar abrem sem login; o login devolve para a reserva.
import 'package:cota_certa/funcionalidades/auth/estado/redirecionamento.dart';
import 'package:cota_certa/funcionalidades/convite/dados/convite_repositorio.dart';
import 'package:cota_certa/rotas.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../apoio/app_teste.dart';
import 'apoio_convite.dart';

void main() {
  test('convite e reserva são rotas públicas; outras /bolao exigem login', () {
    expect(decidirRedirecionamento(destino: Uri.parse('/b/FIRMA7KQ2'), logado: false, nuncaAceitou: null), isNull);
    expect(decidirRedirecionamento(destino: Uri.parse('/b/FIRMA7KQ2/reservar'), logado: false, nuncaAceitou: null), isNull);
    expect(
      decidirRedirecionamento(destino: Uri.parse('/bolao/b1/pedidos'), logado: false, nuncaAceitou: null),
      '/entrar?redirectTo=%2Fbolao%2Fb1%2Fpedidos',
    );
  });

  test('depois do login volta para a reserva', () {
    expect(
      decidirRedirecionamento(
        destino: Uri.parse('/entrar?redirectTo=%2Fb%2FFIRMA7KQ2%2Freservar'),
        logado: true,
        nuncaAceitou: false,
      ),
      '/b/FIRMA7KQ2/reservar',
    );
  });

  testWidgets('código em minúsculas na URL abre o mesmo convite', (t) async {
    final repo = ConviteFalso(resumo: resumoAberto());
    final c = await montarApp(
      t,
      overrides: [...overridesDeConta(), conviteRepositorioProvider.overrideWithValue(repo)],
      local: '/b/firma7kq2',
    );
    await t.pumpAndSettle();
    expect(repo.chamadas, ['obter:FIRMA7KQ2']);
    expect(c.read(rotasProvider).routerDelegate.currentConfiguration.uri.path, '/b/firma7kq2');
  });
}
