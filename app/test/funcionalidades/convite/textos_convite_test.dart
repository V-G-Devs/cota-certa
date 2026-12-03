// Texto do convite (02 §4.2, D-04) e link público.
import 'package:cota_certa/funcionalidades/convite/textos_convite.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('texto do convite com bloco fixo', () {
    final t = textoConvite(
      nomeBolao: 'Bolão da Firma 2026',
      cotaCt: 2500,
      totalCotas: 40,
      maxPorPessoa: 4,
      fechaEm: DateTime.parse('2026-12-30T21:00:00Z'),
      link: 'https://cotacerta.app/b/FIRMA7KQ2',
      organizador: 'Carlos',
    );
    expect(
      t,
      startsWith(
        'Bolão da Mega da Virada: Bolão da Firma 2026. Cada cota custa R\$ 25,00, são 40 cotas (até 4 por pessoa).',
      ),
    );
    expect(t, contains('1. Reserve sua cota no link.'));
    expect(t, contains('2. Pague por Pix direto pra mim.'));
    expect(t, contains('3. Acompanhe quem pagou, os jogos e a foto dos bilhetes.'));
    expect(t, contains('Prazo: 30/12 18:00.'));
    expect(t, contains('https://cotacerta.app/b/FIRMA7KQ2'));
    expect(t, contains('Organização: Carlos.'));
    expect(t, endsWith('O app só organiza. O pagamento é direto comigo. Só participe se conhecer quem organiza.'));
    expect(t.toLowerCase(), isNot(anyOf(contains('compre'), contains('checkout'))));
  });

  test('uma cota por pessoa no singular', () {
    final t = textoConvite(
      nomeBolao: 'Bolão',
      cotaCt: 1000,
      totalCotas: 10,
      maxPorPessoa: 1,
      fechaEm: DateTime.utc(2026, 12, 30, 21),
      link: 'x',
      organizador: 'Ana',
    );
    expect(t, contains('são 10 cotas (até 1 por pessoa).'));
  });

  test('link do convite usa a URL pública', () {
    expect(linkConvite('FIRMA7KQ2'), 'https://cotacerta.app/b/FIRMA7KQ2');
  });

  test('WhatsApp abre wa.me com o texto codificado; sem app, copia', () async {
    Uri? aberto;
    String? copiado;
    await compartilharNoWhatsApp(
      'Oi & tchau',
      abrir: (u) async {
        aberto = u;
        return true;
      },
      copiar: (t) async => copiado = t,
    );
    expect(aberto.toString(), 'https://wa.me/?text=Oi%20%26%20tchau');
    expect(copiado, isNull);

    await compartilharNoWhatsApp('Oi', abrir: (_) async => false, copiar: (t) async => copiado = t);
    expect(copiado, 'Oi');
  });
}
