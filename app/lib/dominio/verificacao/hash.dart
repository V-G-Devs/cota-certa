import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'erro_verificacao.dart';

List<int> _bytes(Object texto) {
  if (texto is String) return utf8.encode(texto);
  if (texto is List<int>) return texto;
  throw const ErroVerificacao('valor_invalido');
}

/// SHA-256 em bytes (32). `String` vira UTF-8; `List<int>` é usado como está.
List<int> sha256Bytes(Object texto) => sha256.convert(_bytes(texto)).bytes;

/// SHA-256 em hexadecimal minúsculo (64 caracteres). Síncrono.
String sha256Hex(Object texto) => sha256.convert(_bytes(texto)).toString();
