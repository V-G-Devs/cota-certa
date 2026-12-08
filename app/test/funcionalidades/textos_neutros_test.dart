// PGX-455: o app roda na Web, Android e iOS; os textos não podem falar de aba ou navegador fora da Web.
import 'package:cota_certa/funcionalidades/fotos/telas/tela_captura_foto.dart';
import 'package:cota_certa/funcionalidades/registro/telas/abas_folha.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('câmera negada: navegador na Web, aparelho no app', () {
    expect(textoCameraNegada(web: true), 'Libere a câmera nas configurações do navegador ou escolha a foto da galeria.');
    expect(textoCameraNegada(web: false), 'Libere a câmera nas configurações do aparelho ou escolha a foto da galeria.');
  });

  test('fila de fotos: aba na Web, app no celular', () {
    expect(textoManterAberto(web: true), startsWith('Mantenha esta aba aberta até enviar.'));
    expect(textoManterAberto(web: false), startsWith('Mantenha o app aberto até enviar.'));
  });

  test('marcações pendentes com plural certo', () {
    expect(textoMarcacoesPendentes(1, web: true), '1 marcação aguardando envio. Mantenha esta aba aberta.');
    expect(textoMarcacoesPendentes(2, web: false), '2 marcações aguardando envio. Mantenha o app aberto.');
  });
}
