import 'package:cota_certa/nucleo/broadcast_bolao.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// PGX-413: o aviso em tempo real recarrega o próprio provider sem o
/// `AssertionError: A provider cannot depend on itself` do Riverpod.
void main() {
  test('broadcast do bolão recarrega o provider que assinou e cancela ao descartar', () async {
    final assinados = <String, void Function()>{};
    final cancelados = <String>[];
    var leituras = 0;

    final provedor = FutureProvider.autoDispose.family<int, String>((ref, bolaoId) async {
      recarregarComBroadcast(ref, bolaoId, 'rateio');
      return ++leituras;
    });

    final container = ProviderContainer(
      overrides: [
        assinarBroadcastBolaoProvider.overrideWithValue((bolaoId, evento, aoReceber) {
          assinados['$bolaoId/$evento'] = aoReceber;
          return () => cancelados.add('$bolaoId/$evento');
        }),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(provedor('b1'), (_, _) {});
    expect(await container.read(provedor('b1').future), 1);

    assinados['b1/rateio']!();
    expect(await container.read(provedor('b1').future), 2);
    expect(container.read(provedor('b1')).hasError, isFalse);

    sub.close();
    await container.pump();
    expect(cancelados, contains('b1/rateio'));
  });
}
