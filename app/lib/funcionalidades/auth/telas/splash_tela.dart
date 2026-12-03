import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../nucleo/marca.dart';
import '../../../nucleo/tema.dart';
import '../estado/onboarding.dart';
import '../estado/sessao.dart';

const _secundarioEscuro = Color(0xFFA9BDB5);
const _pontoApagado = Color(0xFF24413A);

/// A01 Splash (canvas A01-Splash): as três peças chegam, o "certo" passa, a marca aparece.
/// Até 1,8 s; sem animação no modo de acessibilidade; toque pula para o fim.
class SplashTela extends ConsumerStatefulWidget {
  const SplashTela({super.key});
  @override
  ConsumerState<SplashTela> createState() => _SplashTelaState();
}

class _SplashTelaState extends ConsumerState<SplashTela> with SingleTickerProviderStateMixin {
  late final AnimationController _anim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
        ..addStatusListener((s) {
          if (s == AnimationStatus.completed) _talvezAvancar();
        });
  bool _avancou = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_anim.isAnimating || _anim.isCompleted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _anim.value = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _talvezAvancar());
    } else {
      _anim.forward();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _talvezAvancar() {
    if (_avancou || !mounted || !_anim.isCompleted) return;
    final visto = ref.read(onboardingVistoProvider);
    if (visto.isLoading) return; // volta aqui pelo ref.listen quando resolver
    _avancou = true;
    context.go(destinoInicial(
      logado: ref.read(sessaoProvider) != null,
      onboardingVisto: visto.value ?? false, // erro de armazenamento: mostra a apresentação
    ));
  }

  void _pular() {
    if (_anim.isCompleted) {
      _talvezAvancar();
    } else {
      _anim.value = 1; // dispara o status "completed"
    }
  }

  Animation<double> _faixa(double de, double ate, [Curve curva = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _anim, curve: Interval(de, ate, curve: curva));

  @override
  Widget build(BuildContext context) {
    ref.listen(onboardingVistoProvider, (_, _) => _talvezAvancar());
    const volta = Cubic(.34, 1.3, .64, 1);
    final ouro = _faixa(.06, .44, volta);
    final esmeralda = _faixa(.13, .50, volta);
    final menta = _faixa(.19, .56, volta);
    final certo = _faixa(.52, 1, Curves.linear);
    final palavra = _faixa(.64, .86);
    final slogan = _faixa(.72, .94);
    final rodape = _faixa(.78, 1);

    Widget subir(Animation<double> a, Widget filho) => AnimatedBuilder(
          animation: a,
          builder: (_, child) => Opacity(
            opacity: a.value.clamp(0.0, 1.0),
            child: Transform.translate(offset: Offset(0, 12 * (1 - a.value)), child: child),
          ),
          child: filho,
        );

    return Scaffold(
      backgroundColor: CoresCotaCerta.tinta,
      body: Semantics(
        button: true,
        label: 'Continuar',
        child: GestureDetector(
          key: const Key('splash-avancar'),
          behavior: HitTestBehavior.opaque,
          onTap: _pular,
          child: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(colors: [
                                Color(0x1A3DDC97),
                                Color(0x083DDC97),
                                Color(0x003DDC97),
                              ], stops: [0, .55, 1]),
                            ),
                            padding: const EdgeInsets.all(36),
                            child: AnimatedBuilder(
                              animation: _anim,
                              builder: (_, _) => MarcaCotaCerta(
                                tamanho: 188,
                                entrada: (ouro.value, esmeralda.value, menta.value),
                                checagem: certo.value,
                              ),
                            ),
                          ),
                          subir(
                            palavra,
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 24),
                              child: FittedBox(fit: BoxFit.scaleDown, child: PalavraMarca(tamanho: 42, escuro: true)),
                            ),
                          ),
                          const SizedBox(height: 14),
                          subir(
                            slogan,
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 24),
                              child: Text(
                                'Bolão entre amigos, tudo certinho.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 16, color: _secundarioEscuro),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                subir(
                  rodape,
                  Padding(
                    padding: const EdgeInsets.only(bottom: 46),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (final cor in const [_pontoApagado, CoresCotaCerta.menta, _pontoApagado])
                              Container(
                                width: 6,
                                height: 6,
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          'MEGA DA VIRADA 2026',
                          semanticsLabel: 'Mega da Virada 2026',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.7,
                            color: _secundarioEscuro,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
