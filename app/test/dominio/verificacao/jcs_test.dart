import 'package:cota_certa/dominio/verificacao/erro_verificacao.dart';
import 'package:cota_certa/dominio/verificacao/hash.dart';
import 'package:cota_certa/dominio/verificacao/jcs.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher _erro(String codigo) =>
    throwsA(isA<ErroVerificacao>().having((e) => e.codigo, 'codigo', codigo));

void main() {
  test('sha256 de texto e de bytes', () {
    const abc = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
    expect(sha256Hex(''), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    expect(sha256Hex('abc'), abc);
    expect(sha256Hex([0x61, 0x62, 0x63]), abc);
    expect(sha256Hex('é'), '4a99557e4033c3539de2eb65472017cad5f9557f7a0625a09f1c3f6e2ba69c4c');
    expect(sha256Bytes('abc').length, 32);
  });

  test('sha256 recusa tipo que não é texto nem bytes', () {
    expect(() => sha256Hex(42), _erro('valor_invalido'));
  });

  test('jcs: literais, aninhamento e ordem de chaves', () {
    expect(canonicalizar(null), 'null');
    expect(canonicalizar(true), 'true');
    expect(canonicalizar(<Object?>[]), '[]');
    expect(canonicalizar(<String, Object?>{}), '{}');
    expect(
      canonicalizar({
        'b': 2,
        'a': {
          'd': [3, 1],
          'c': 'x',
        },
      }),
      '{"a":{"c":"x","d":[3,1]},"b":2}',
    );
  });

  test('jcs recusa double (mesmo inteiro), fora de 2^53 e tipos não JSON', () {
    expect(() => canonicalizar(1.5), _erro('numero_nao_inteiro'));
    expect(() => canonicalizar(1.0), _erro('numero_nao_inteiro'));
    expect(() => canonicalizar(9007199254740992), _erro('numero_nao_inteiro'));
    expect(() => canonicalizar(-9007199254740992), _erro('numero_nao_inteiro'));
    expect(() => canonicalizar(DateTime(2026)), _erro('valor_invalido'));
    expect(() => canonicalizar({1: 'a'}), _erro('valor_invalido'));
    expect(() => canonicalizar(<int>{1}), _erro('valor_invalido'));
  });

  test('Review Focus 3: controles curtos, \\u00xx minúsculo, acento e emoji literais', () {
    expect(
      canonicalizar('\b\f\n\r\t\u0000\u001f\u007f'),
      r'"\b\f\n\r\t\u0000\u001f'
      '\u007f"',
    );
    expect(canonicalizar('ação 😀 /'), '"ação 😀 /"');
  });

  test('Review Focus 3: surrogate sozinho é recusado (alto, baixo e em chave)', () {
    expect(() => canonicalizar('\ud800'), _erro('texto_invalido'));
    expect(() => canonicalizar('a\udc00b'), _erro('texto_invalido'));
    expect(() => canonicalizar({'\ud800': 1}), _erro('texto_invalido'));
  });
}
