import 'package:cota_certa/nucleo/whatsapp.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('link do WhatsApp codifica o texto e limpa dígitos do telefone', () {
    expect(
      linkWhatsApp('3 de 10 cotas pagas').toString(),
      'https://wa.me/?text=3%20de%2010%20cotas%20pagas',
    );
    expect(
      linkWhatsApp('Oi', telefone: '+55 11 98765-4321').toString(),
      'https://wa.me/5511987654321?text=Oi',
    );
  });
}
