import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/marca.dart';
import '../../../nucleo/tema.dart';
import '../estado/onboarding.dart';

/// A02 Onboarding (canvas A02-Onboarding): três passos, "Pular", "Continuar" e "Começar".
class OnboardingTela extends ConsumerStatefulWidget {
  const OnboardingTela({super.key});
  @override
  ConsumerState<OnboardingTela> createState() => _OnboardingTelaState();
}

class _OnboardingTelaState extends ConsumerState<OnboardingTela> {
  final _paginas = PageController();
  int _passo = 0;

  @override
  void dispose() {
    _paginas.dispose();
    super.dispose();
  }

  Future<void> _concluir() async {
    await ref.read(onboardingVistoProvider.notifier).marcarVisto();
    if (mounted) context.go('/entrar');
  }

  void _irPara(int passo) {
    final reduzir = MediaQuery.disableAnimationsOf(context);
    if (reduzir) {
      _paginas.jumpToPage(passo);
    } else {
      _paginas.animateToPage(passo, duration: const Duration(milliseconds: 350), curve: const Cubic(.2, .8, .2, 1));
    }
  }

  @override
  Widget build(BuildContext context) {
    final ultimo = _passo == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
              child: Row(
                children: [
                  const ExcludeSemantics(child: MarcaCotaCerta(tamanho: 26)),
                  const SizedBox(width: 8),
                  const Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: PalavraMarca())),
                  const Spacer(),
                  TextButton(
                    onPressed: _concluir,
                    style: TextButton.styleFrom(
                      foregroundColor: CoresCotaCerta.textoSecundario,
                      minimumSize: const Size(44, 44),
                      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    child: const Text('Pular'),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _paginas,
                onPageChanged: (p) => setState(() => _passo = p),
                children: [
                  for (var i = 0; i < _slides.length; i++) _Slide(numero: i + 1, slide: _slides[i]),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 34),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _slides.length; i++)
                        Semantics(
                          button: true,
                          selected: i == _passo,
                          label: 'Passo ${i + 1}',
                          child: InkResponse(
                            onTap: () => _irPara(i),
                            radius: 22,
                            child: SizedBox(
                              width: 32,
                              height: 44,
                              child: Center(
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 350),
                                  curve: const Cubic(.2, .8, .2, 1),
                                  width: i == _passo ? 26 : 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: i == _passo ? CoresCotaCerta.esmeralda : const Color(0xFFD6D0C3),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ultimo
                        ? FilledButton(onPressed: _concluir, child: const Text('Começar'))
                        : FilledButton(
                            onPressed: () => _irPara(_passo + 1),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [Text('Continuar'), SizedBox(width: 8), Icon(Icons.arrow_forward, size: 18)],
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _DadosSlide = ({String titulo, String texto, bool escuro, Widget Function() palco});

final List<_DadosSlide> _slides = [
  (
    titulo: 'Organize o bolão da galera',
    texto: 'Mande o convite pelo WhatsApp, cada um reserva suas cotas e você vê na hora quem já pagou.',
    escuro: false,
    palco: () => const _PalcoConvite(),
  ),
  (
    titulo: 'O dinheiro vai direto para quem organiza',
    texto: 'O pagamento vai direto para o organizador. O Cota Certa não recebe nem guarda dinheiro.',
    escuro: true,
    palco: () => const _PalcoPix(),
  ),
  (
    titulo: 'Tudo selado e conferido',
    texto:
        'A lista de jogos é selada com um código público, as fotos dos bilhetes ficam com horário e o resultado é conferido sozinho.',
    escuro: false,
    palco: () => const _PalcoSelo(),
  ),
];

class _Slide extends StatelessWidget {
  const _Slide({required this.numero, required this.slide});
  final int numero;
  final _DadosSlide slide;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Container(
              margin: const EdgeInsets.fromLTRB(20, 6, 20, 0),
              width: double.infinity,
              decoration: BoxDecoration(
                color: slide.escuro ? CoresCotaCerta.tinta : CoresCotaCerta.papel,
                borderRadius: BorderRadius.circular(32),
                boxShadow: const [
                  BoxShadow(color: Color(0x0A0A1F1A), offset: Offset(0, 1)),
                  BoxShadow(color: Color(0x470A1F1A), offset: Offset(0, 12), blurRadius: 32, spreadRadius: -18),
                ],
              ),
              // desenhado na largura do canvas (390 - 2×20) e reduzido em telas estreitas
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(width: 350, child: Padding(padding: const EdgeInsets.all(22), child: slide.palco())),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$numero de 3',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .7,
                    color: CoresCotaCerta.esmeralda,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  slide.titulo,
                  style: textos.headlineMedium?.copyWith(fontSize: 28, height: 1.1, color: CoresCotaCerta.tinta),
                ),
                const SizedBox(height: 10),
                Text(slide.texto, style: const TextStyle(fontSize: 16, color: CoresCotaCerta.textoSecundario)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ---- ilustrações (só decoração; fora da árvore de acessibilidade) ----

class _Avatar extends StatelessWidget {
  const _Avatar(this.iniciais, this.cor, {this.tamanho = 34});
  final String iniciais;
  final Color cor;
  final double tamanho;
  @override
  Widget build(BuildContext context) => Container(
        width: tamanho,
        height: tamanho,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
        child: Text(
          iniciais,
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: tamanho * .34, color: CoresCotaCerta.tinta),
        ),
      );
}

class _Etiqueta extends StatelessWidget {
  const _Etiqueta(this.texto, this.fundo, this.cor);
  final String texto;
  final Color fundo;
  final Color cor;
  @override
  Widget build(BuildContext context) => Container(
        height: 26,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(999)),
        child: Text(texto, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cor)),
      );
}

const _avA = Color(0xFFBFE9D5);
const _avB = Color(0xFFF8DFA6);
const _avC = Color(0xFFD6E2F5);
const _mono = TextStyle(fontFamily: 'monospace', fontSize: 12.5, letterSpacing: .25);

class _PalcoConvite extends StatelessWidget {
  const _PalcoConvite();

  Widget _pessoa(String ini, Color cor, String nome, String cotas, bool pagou) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(color: CoresCotaCerta.nuvem, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            _Avatar(ini, cor),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nome, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  Text(cotas, style: const TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            pagou
                ? const _Etiqueta('Pagou', Color(0xFFE1F6EC), Color(0xFF0A5E43))
                : const _Etiqueta('Pix pendente', Color(0xFFFCEFC9), Color(0xFF6B4A00)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(right: 34, bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: const BoxDecoration(
              color: Color(0xFFE1F6EC),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomRight: Radius.circular(20),
                bottomLeft: Radius.circular(6),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Carlos A. Silva',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0A4A35))),
                const SizedBox(height: 6),
                const Text('Bora fazer o bolão da firma? Reserva tua cota aqui:', style: TextStyle(fontSize: 14)),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: CoresCotaCerta.papel, borderRadius: BorderRadius.circular(14)),
                  child: const Row(
                    children: [
                      MarcaCotaCerta(),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Bolão da Firma 2026', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                            Text('cotacerta.app/b/FIRMA26',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _pessoa('AP', _avA, 'Ana P.', '2 cotas', true),
          _pessoa('BL', _avC, 'Bruno L.', '2 cotas', false),
          _pessoa('HM', _avB, 'Helena M.', '1 cota', true),
        ],
      );
}

class _PalcoPix extends StatelessWidget {
  const _PalcoPix();

  Widget _no(String ini, Color cor, String nome, String papel) => SizedBox(
        width: 110,
        child: Column(
          children: [
            _Avatar(ini, cor, tamanho: 64),
            const SizedBox(height: 8),
            Text(nome,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: CoresCotaCerta.nuvem)),
            Text(papel, style: const TextStyle(fontSize: 12, color: Color(0xFFA9BDB5))),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Column(
        children: [
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _no('BL', _avC, 'Bruno L.', 'participante'),
              const Padding(
                padding: EdgeInsets.only(top: 22),
                child: Icon(Icons.arrow_forward, color: CoresCotaCerta.menta, size: 20),
              ),
              _no('CA', _avA, 'Carlos A. Silva', 'organizador'),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: CoresCotaCerta.menta, borderRadius: BorderRadius.circular(999)),
            child: const Text('Pix de R\$ 25,00 direto para Carlos',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: CoresCotaCerta.tinta)),
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: CoresCotaCerta.tintaElevada, borderRadius: BorderRadius.circular(16)),
            child: const Row(
              children: [
                MarcaCotaCerta(tamanho: 24),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'O Cota Certa só organiza: mostra a chave, guarda o comprovante e avisa quando confirmar.',
                    style: TextStyle(fontSize: 13, color: CoresCotaCerta.nuvem),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
}

class _PalcoSelo extends StatelessWidget {
  const _PalcoSelo();

  static const _rotulo = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: .7,
    color: CoresCotaCerta.textoSecundario,
  );

  Widget _jogo(String n, String dezenas) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [Text('Jogo $n', style: _mono), Text(dezenas, style: _mono.copyWith(fontWeight: FontWeight.w700))],
        ),
      );

  Widget _bola(String n, bool acerto) => Container(
        width: 32,
        height: 32,
        margin: const EdgeInsets.only(right: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: acerto ? CoresCotaCerta.ouro : CoresCotaCerta.papel,
          shape: BoxShape.circle,
          border: acerto ? null : Border.all(color: CoresCotaCerta.linha, width: 1.5),
        ),
        child: Text(n,
            style: const TextStyle(fontFamily: 'ClashDisplay', fontWeight: FontWeight.w600, fontSize: 13)),
      );

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('LISTA SELADA', style: _rotulo),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: CoresCotaCerta.tinta, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.lock_outline, size: 14, color: CoresCotaCerta.menta),
                    const SizedBox(width: 6),
                    Text('A3F9-77C2',
                        style: _mono.copyWith(fontSize: 13, fontWeight: FontWeight.w700, color: CoresCotaCerta.menta)),
                  ],
                ),
              ),
            ],
          ),
          _jogo('01', '06 10 17 23 41 58'),
          _jogo('02', '03 10 17 29 44 51'),
          _jogo('05', '04 10 17 22 44 55'),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                width: 44,
                height: 30,
                decoration: BoxDecoration(color: CoresCotaCerta.nuvem, borderRadius: BorderRadius.circular(6)),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Foto · antes das 22h de 31/12',
                    style: TextStyle(fontSize: 12, color: CoresCotaCerta.textoSecundario)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Text('CONFERIDO SOZINHO', style: _rotulo),
          const SizedBox(height: 8),
          Wrap(
            runSpacing: 6,
            children: [
              _bola('04', true),
              _bola('10', true),
              _bola('17', true),
              _bola('29', false),
              _bola('44', true),
              _bola('55', true),
            ],
          ),
          const SizedBox(height: 10),
          const _Etiqueta('1 quina · 3 quadras', Color(0xFFF9E2A8), Color(0xFF5E4100)),
        ],
      );
}
