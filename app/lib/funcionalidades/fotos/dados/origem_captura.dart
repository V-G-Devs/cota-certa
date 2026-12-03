import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

/// Heurística de origem da captura (D-13.8): nunca garante prova; a prova é hash + horário do servidor + carimbo.
String? origemCaptura({
  required bool viaCamera,
  required DateTime abertoEm,
  required DateTime? ultimaModificacao,
}) {
  if (!viaCamera) return 'galeria';
  if (ultimaModificacao == null) return null;
  final limite = abertoEm.subtract(const Duration(seconds: 5));
  return ultimaModificacao.isBefore(limite) ? null : 'camera';
}

/// SHA-256 em hexadecimal minúsculo dos bytes exatos da foto antes do envio.
String sha256Hex(Uint8List bytes) => crypto.sha256.convert(bytes).toString();
