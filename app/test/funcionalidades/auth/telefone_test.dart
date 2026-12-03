import 'package:cota_certa/funcionalidades/auth/dados/telefone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('normaliza formatos brasileiros', () {
    expect(normalizarTelefoneBr('(69) 99999-0002'), '+5569999990002');
    expect(normalizarTelefoneBr('+55 69 99999 0002'), '+5569999990002');
    expect(normalizarTelefoneBr('069999990002'), '+5569999990002');
    expect(normalizarTelefoneBr('6933330002'), isNull); // 10 dígitos
    expect(normalizarTelefoneBr('69899990002'), isNull); // não começa com 9
    expect(formatarTelefoneBr('+5569999990002'), '(69) 99999-0002');
  });

  // Review Focus 2: recusar antes de gastar SMS.
  test('Review Focus 2: máscara, espaços, +55, zero do DDD e só 10 dígitos', () {
    expect(normalizarTelefoneBr('  69 9 9999-0002  '), '+5569999990002');
    expect(normalizarTelefoneBr('55 69 99999-0002'), '+5569999990002');
    expect(normalizarTelefoneBr('(069) 99999-0002'), '+5569999990002');
    expect(normalizarTelefoneBr('+55 (69) 3333-0002'), isNull);
    expect(normalizarTelefoneBr('55999990002'), '+5555999990002'); // DDD 55 (RS) não é o país
    expect(normalizarTelefoneBr('(09) 99999-0002'), isNull); // DDD inválido
    expect(normalizarTelefoneBr('+1 202 555 0100'), isNull);
    expect(normalizarTelefoneBr(''), isNull);
    expect(normalizarTelefoneBr('abc'), isNull);
    expect(normalizarTelefoneBr('699999900021'), isNull); // 12 dígitos sem zero na frente
  });

  test('formata o número de teste do Supabase local', () {
    expect(formatarTelefoneBr('+5569900000001'), '(69) 90000-0001');
    expect(formatarTelefoneBr('5569900000001'), '(69) 90000-0001');
    expect(formatarTelefoneBr('qualquer'), 'qualquer');
  });
}
