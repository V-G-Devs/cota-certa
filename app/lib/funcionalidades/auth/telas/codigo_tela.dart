import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OtpChannel;

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/tema.dart';
import '../../conta/dados/modelos.dart';
import '../../conta/estado/minha_conta.dart';
import '../dados/captcha.dart';
import '../dados/erros_auth.dart';
import '../dados/telefone.dart';
import '../estado/redirecionamento.dart';
import '../estado/sessao.dart';

const _espera = 60;

/// A04 Código (canvas A04-Codigo): 6 dígitos, confirma sozinho no 6º; reenvio depois de 60 s.
class CodigoTela extends ConsumerStatefulWidget {
  const CodigoTela({super.key, this.verificarAceites = true});
  final bool verificarAceites;
  @override
  ConsumerState<CodigoTela> createState() => _CodigoTelaState();
}

class _CodigoTelaState extends ConsumerState<CodigoTela> {
  final _codigo = TextEditingController();
  final _foco = FocusNode();
  bool _confirmando = false;
  bool _saindo = false; // a própria A04 está levando a pessoa adiante
  bool _reenviando = false;
  String? _erro;
  bool _semRede = false;
  String? _info;
  int _restante = _espera;
  Timer? _relogio;

  @override
  void initState() {
    super.initState();
    _contar(_espera);
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _codigo.dispose();
    _foco.dispose();
    super.dispose();
  }

  void _contar(int segundos) {
    _relogio?.cancel();
    _restante = segundos;
    _relogio = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _restante--);
      if (_restante <= 0) t.cancel();
    });
  }

  Future<void> _confirmar(FluxoLogin fluxo) async {
    if (_confirmando || _codigo.text.length != 6) return;
    setState(() {
      _confirmando = true;
      _erro = null;
      _semRede = false;
    });
    try {
      final sessao = await ref
          .read(autenticacaoRepositorioProvider)
          .confirmarCodigo(telefoneE164: fluxo.telefoneE164, codigo: _codigo.text);
      if (sessao != null) ref.read(sessaoProvider.notifier).definir(sessao);
      if (fluxo.reautenticar) ref.read(reautenticacoesProvider.notifier).registrar();
      MinhaConta? conta;
      if (widget.verificarAceites) {
        try {
          conta = await ref.read(minhaContaProvider.future);
        } catch (_) {
          // conta indisponível agora: o redirecionamento cuida dos termos quando ela carregar
        }
      }
      final destino = destinoSeguro(fluxo.redirectTo);
      // L-63: pedir a exclusão não exige aceitar termos nem declarar 18+
      final privacidade = Uri.parse(destino).path.startsWith('/privacidade/');
      final alvo = conta?.aceitesPendentes == true && !fluxo.reautenticar && !privacidade
          ? '/conta/termos?redirectTo=${Uri.encodeComponent(destino)}'
          : destino;
      _saindo = true;
      ref.read(fluxoLoginProvider.notifier).limpar();
      if (mounted) context.go(alvo);
    } on ErroApp catch (e) {
      if (!mounted) return;
      setState(() {
        _confirmando = false;
        _semRede = e.codigo == 'sem_conexao';
        _erro = e.mensagem;
        if (!_semRede) _codigo.clear();
      });
      // PGX-418: só depois do quadro em que o campo volta a ficar habilitado.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _foco.requestFocus();
      });
    }
  }

  Future<String?> _pedirCaptcha() {
    final captcha = ref.read(captchaProvider);
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: CoresCotaCerta.papel,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (folha) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Confirme que você não é um robô',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
              const SizedBox(height: 16),
              captcha.construir(aoResolver: (t) {
                if (Navigator.of(folha).canPop()) Navigator.of(folha).pop(t);
              }),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _reenviar(FluxoLogin fluxo, OtpChannel canal) async {
    final token = await _pedirCaptcha();
    if (token == null || !mounted) return;
    setState(() {
      _reenviando = true;
      _erro = null;
      _info = null;
    });
    try {
      await ref
          .read(autenticacaoRepositorioProvider)
          .enviarCodigo(telefoneE164: fluxo.telefoneE164, captchaToken: token, canal: canal);
      _contar(_espera);
      setState(() => _info = canal == fluxo.canal
          ? 'Código reenviado.'
          : canal == OtpChannel.whatsapp
              ? 'Código enviado pelo WhatsApp.'
              : 'Código enviado por SMS.');
    } on ErroLimiteEnvio catch (e) {
      _contar(e.segundos);
    } on ErroApp catch (e) {
      setState(() => _erro = e.mensagem);
    } finally {
      // PGX-444: sem reiniciar o captcha; ele vivia no modal, já fechado, e cada
      // reenvio abre um modal com captcha novo.
      if (mounted) setState(() => _reenviando = false);
    }
  }

  void _trocarNumero(FluxoLogin fluxo) {
    _saindo = true;
    ref.read(fluxoLoginProvider.notifier).limpar();
    final r = fluxo.redirectTo;
    context.go(r == null ? '/entrar' : '/entrar?redirectTo=${Uri.encodeComponent(r)}');
  }

  @override
  Widget build(BuildContext context) {
    final fluxo = ref.watch(fluxoLoginProvider);
    if (fluxo == null) {
      if (_saindo) return const Scaffold();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ref.read(fluxoLoginProvider) == null) context.go('/entrar');
      });
      return const Scaffold();
    }
    final whatsapp = ref.watch(recursosLoginProvider).value?.otpWhatsapp ?? false;
    final reserva = fluxo.canal == OtpChannel.whatsapp ? OtpChannel.sms : OtpChannel.whatsapp;
    final podeReenviar = _restante <= 0 && !_reenviando;
    const muted = TextStyle(fontSize: 15, color: CoresCotaCerta.textoSecundario);

    return Scaffold(
      body: CorpoLimitado(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Voltar',
                icon: const Icon(Icons.arrow_back),
                onPressed: () => _trocarNumero(fluxo),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const TituloTela('Digite o código'),
                    const SizedBox(height: 8),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: fluxo.canal == OtpChannel.whatsapp ? 'Enviado pelo WhatsApp para ' : 'Enviado para ',
                            ),
                            TextSpan(
                              text: formatarTelefoneBr(fluxo.telefoneE164),
                              style: const TextStyle(fontWeight: FontWeight.w700, color: CoresCotaCerta.tinta),
                            ),
                            const TextSpan(text: ' · '),
                          ]),
                          style: muted,
                        ),
                        TextButton(
                          onPressed: () => _trocarNumero(fluxo),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            minimumSize: const Size(0, 44),
                            foregroundColor: CoresCotaCerta.esmeralda,
                            textStyle: const TextStyle(fontWeight: FontWeight.w700, decoration: TextDecoration.underline),
                          ),
                          child: const Text('Trocar número'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'CÓDIGO DE 6 DÍGITOS',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: .7,
                        color: CoresCotaCerta.textoSecundario,
                      ),
                    ),
                    const SizedBox(height: 10),
                    _CaixasCodigo(
                      controle: _codigo,
                      foco: _foco,
                      habilitado: !_confirmando,
                      aoCompletar: () => _confirmar(fluxo),
                      aoMudar: () => setState(() {}),
                    ),
                    if (_erro != null) ...[
                      const SizedBox(height: 12),
                      FaixaAviso(
                        _erro!,
                        tipo: TipoFaixa.erro,
                        acao: _semRede
                            ? TextButton(onPressed: () => _confirmar(fluxo), child: const Text('Tentar novamente'))
                            : null,
                      ),
                    ],
                    if (_info != null) ...[
                      const SizedBox(height: 12),
                      FaixaAviso(_info!),
                    ],
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
                      decoration: BoxDecoration(
                        color: CoresCotaCerta.papel,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: const [
                          BoxShadow(color: Color(0x470A1F1A), offset: Offset(0, 12), blurRadius: 32, spreadRadius: -18),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _restante > 0 ? 'Reenviar em ${minutosSegundos(_restante)}' : 'Pode pedir outro código',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const Text(
                            'Não chegou? Confira se o número está certo.',
                            style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario),
                          ),
                          TextButton(
                            onPressed: podeReenviar ? () => _reenviar(fluxo, fluxo.canal) : null,
                            child: const Text('Reenviar código'),
                          ),
                        ],
                      ),
                    ),
                    // D-19: com a flag ligada, o outro canal fica como reserva (SMS quando veio pelo WhatsApp).
                    if (whatsapp) ...[
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _reenviando ? null : () => _reenviar(fluxo, reserva),
                          icon: Icon(reserva == OtpChannel.sms ? Icons.sms_outlined : Icons.chat_outlined),
                          label: Text(reserva == OtpChannel.sms ? 'Receber por SMS' : 'Receber pelo WhatsApp'),
                          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const FaixaAviso('Ninguém do Cota Certa pede este código, nem o organizador.'),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _codigo.text.length == 6 && !_confirmando ? () => _confirmar(fluxo) : null,
                  child: _confirmando
                      ? const SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: CoresCotaCerta.papel),
                        )
                      : const Text('Confirmar'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Seis caixas desenhadas sobre um único campo de texto (cola, preenchimento automático do SMS
/// e leitor de tela funcionam como num campo comum).
class _CaixasCodigo extends StatelessWidget {
  const _CaixasCodigo({
    required this.controle,
    required this.foco,
    required this.habilitado,
    required this.aoCompletar,
    required this.aoMudar,
  });
  final TextEditingController controle;
  final FocusNode foco;
  final bool habilitado;
  final VoidCallback aoCompletar;
  final VoidCallback aoMudar;

  @override
  Widget build(BuildContext context) {
    final texto = controle.text;
    return SizedBox(
      height: 64,
      child: Stack(
        children: [
          // As caixas são só desenho; o leitor de tela lê o campo (PGX-414).
          ExcludeSemantics(
            child: Row(
            children: [
              for (var i = 0; i < 6; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: CoresCotaCerta.papel,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        width: 1.5,
                        color: i == texto.length && foco.hasFocus
                            ? CoresCotaCerta.esmeralda
                            : i < texto.length
                                ? const Color(0xFFC9D9D1)
                                : CoresCotaCerta.linha,
                      ),
                    ),
                    child: Text(
                      i < texto.length ? texto[i] : '',
                      style: const TextStyle(fontFamily: 'ClashDisplay', fontWeight: FontWeight.w600, fontSize: 28),
                    ),
                  ),
                ),
              ],
            ],
            ),
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              alwaysIncludeSemantics: true,
              child: TextField(
                key: const Key('campo-codigo'),
                controller: controle,
                focusNode: foco,
                enabled: habilitado,
                autofocus: true,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                showCursor: false,
                decoration: const InputDecoration(border: InputBorder.none, labelText: 'Código de 6 dígitos'),
                onChanged: (v) {
                  aoMudar();
                  if (v.length == 6) aoCompletar();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
