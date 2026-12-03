import 'package:cota_certa/nucleo/idempotencia.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ChavesDeAcao', () {
    test('a mesma ação ainda não concluída reusa a chave (repetição após falha de rede)', () {
      final chaves = ChavesDeAcao();
      final primeira = chaves.para('x14:p1:confirmar');
      expect(chaves.para('x14:p1:confirmar'), primeira);
    });

    test('ações diferentes têm chaves diferentes', () {
      final chaves = ChavesDeAcao();
      expect(chaves.para('x14:p1:confirmar'), isNot(chaves.para('x14:p2:confirmar')));
    });

    test('depois de concluída, repetir a ação é outra ação com chave nova', () {
      final chaves = ChavesDeAcao();
      final primeira = chaves.para('x15:a1:2500');
      chaves.concluir('x15:a1:2500');
      expect(chaves.para('x15:a1:2500'), isNot(primeira));
    });

    test('a chave tem o tamanho aceito pelo servidor (8 a 200)', () {
      final chave = ChavesDeAcao().para('cancelar');
      expect(chave.length, inInclusiveRange(8, 200));
    });
  });
}
