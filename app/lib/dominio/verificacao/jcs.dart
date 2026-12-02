import 'erro_verificacao.dart';

const _maxSeguro = 9007199254740991; // 2^53 - 1

/// Texto canônico JCS (RFC 8785), port de `supabase/functions/_shared/dominio/jcs.ts`.
///
/// Aceita `null`, `bool`, `int` em ±(2^53−1), `String`, `List` e `Map` com chaves `String`.
/// `double` é sempre recusado (`numero_nao_inteiro`), surrogate sozinho dá `texto_invalido` e
/// qualquer outro tipo `valor_invalido`. Chaves ordenadas por `String.compareTo` (unidades UTF-16,
/// igual ao JS). Escrito à mão: o escape de `jsonEncode` não é garantido igual ao JCS.
String canonicalizar(Object? valor) {
  final saida = StringBuffer();
  _escrever(valor, saida);
  return saida.toString();
}

void _escrever(Object? valor, StringBuffer saida) {
  if (valor == null) {
    saida.write('null');
  } else if (valor is bool) {
    saida.write(valor ? 'true' : 'false');
  } else if (valor is int) {
    // Na Web um double inteiro também é `int`; o domínio nunca passa de 2^53, e os testes rodam na VM.
    if (valor > _maxSeguro || valor < -_maxSeguro) {
      throw const ErroVerificacao('numero_nao_inteiro');
    }
    saida.write(valor.toString());
  } else if (valor is double) {
    throw const ErroVerificacao('numero_nao_inteiro');
  } else if (valor is String) {
    _texto(valor, saida);
  } else if (valor is List) {
    saida.write('[');
    for (var i = 0; i < valor.length; i++) {
      if (i > 0) saida.write(',');
      _escrever(valor[i], saida);
    }
    saida.write(']');
  } else if (valor is Map) {
    if (valor.keys.any((k) => k is! String)) throw const ErroVerificacao('valor_invalido');
    final chaves = valor.keys.cast<String>().toList()..sort((a, b) => a.compareTo(b));
    saida.write('{');
    for (var i = 0; i < chaves.length; i++) {
      if (i > 0) saida.write(',');
      _texto(chaves[i], saida);
      saida.write(':');
      _escrever(valor[chaves[i]], saida);
    }
    saida.write('}');
  } else {
    throw const ErroVerificacao('valor_invalido');
  }
}

const _curtos = <int, String>{
  0x08: r'\b',
  0x09: r'\t',
  0x0a: r'\n',
  0x0c: r'\f',
  0x0d: r'\r',
  0x22: r'\"',
  0x5c: r'\\',
};

void _texto(String s, StringBuffer saida) {
  saida.write('"');
  final unidades = s.codeUnits;
  for (var i = 0; i < unidades.length; i++) {
    final u = unidades[i];
    if (u >= 0xd800 && u <= 0xdbff) {
      final prox = i + 1 < unidades.length ? unidades[i + 1] : -1;
      if (prox < 0xdc00 || prox > 0xdfff) throw const ErroVerificacao('texto_invalido');
      saida.writeCharCode(u);
      saida.writeCharCode(prox);
      i++;
      continue;
    }
    if (u >= 0xdc00 && u <= 0xdfff) throw const ErroVerificacao('texto_invalido');
    final curto = _curtos[u];
    if (curto != null) {
      saida.write(curto);
    } else if (u < 0x20) {
      saida.write(r'\u');
      saida.write(u.toRadixString(16).padLeft(4, '0'));
    } else {
      saida.writeCharCode(u);
    }
  }
  saida.write('"');
}
