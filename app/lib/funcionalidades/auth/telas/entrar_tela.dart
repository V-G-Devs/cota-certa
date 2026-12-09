import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OtpChannel;

import '../../../nucleo/componentes.dart';
import '../../../nucleo/erros.dart';
import '../../../nucleo/marca.dart';
import '../../../nucleo/tema.dart';
import '../../conta/estado/minha_conta.dart';
import '../../conta/telas/folha_documento.dart';
import '../dados/captcha.dart';
import '../dados/erros_auth.dart';
import '../dados/telefone.dart';
import '../estado/sessao.dart';

/// A03 Entrar com celular (canvas A03-Login). `reautenticar` = confirmar o celular de novo
/// (pedido de exclusão, D-14.7): o número vem da conta.
class EntrarTela extends ConsumerStatefulWidget {
  const EntrarTela({super.key, this.redirectTo, this.reautenticar = false});
  final String? redirectTo;
  final bool reautenticar;

  @override
  ConsumerState<EntrarTela> createState() => _EntrarTelaState();
}

class _EntrarTelaState extends ConsumerState<EntrarTela> {
  final _celular = TextEditingController();
  late final Captcha _captcha = ref.read(captchaProvider);
  late final Widget _widgetCaptcha = _captcha.construir(
    aoResolver: (t) => setState(() => _token = t),
    aoExpirar: () => setState(() => _token = null),
  );
  String? _token;
  bool _enviando = false;
  String? _erro;
  int _esperar = 0;
  Timer? _relogio;

  @override
  void initState() {
    super.initState();
    if (widget.reautenticar) {
      final tel = ref.read(minhaContaProvider).value?.telefoneE164;
      if (tel != null && tel.length > 3) _celular.text = tel.substring(3);
    }
  }

  @override
  void dispose() {
    _relogio?.cancel();
    _celular.dispose();
    super.dispose();
  }

  String? get _e164 => normalizarTelefoneBr(_celular.text);

  bool get _mostrarErroNumero {
    final digitos = _celular.text.replaceAll(RegExp(r'\D'), '').length;
    return digitos >= 11 && _e164 == null;
  }

  void _contar(int segundos) {
    _relogio?.cancel();
    setState(() => _esperar = segundos);
    _relogio = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _esperar--);
      if (_esperar <= 0) {
        t.cancel();
        setState(() => _erro = null);
      }
    });
  }

  Future<void> _enviar() async {
    final tel = _e164, token = _token;
    if (tel == null || token == null) return;
    setState(() {
      _enviando = true;
      _erro = null;
    });
    // D-19: WhatsApp primeiro quando a flag está ligada; o SMS fica como reserva na tela do código.
    final canal = (ref.read(recursosLoginProvider).value?.otpWhatsapp ?? false) ? OtpChannel.whatsapp : OtpChannel.sms;
    try {
      await ref
          .read(autenticacaoRepositorioProvider)
          .enviarCodigo(telefoneE164: tel, captchaToken: token, canal: canal);
      ref.read(fluxoLoginProvider.notifier).iniciar(
            FluxoLogin(
              telefoneE164: tel,
              redirectTo: widget.redirectTo,
              reautenticar: widget.reautenticar,
              canal: canal,
            ),
          );
      if (mounted) context.push('/entrar/codigo');
    } on ErroLimiteEnvio catch (e) {
      _contar(e.segundos);
    } on ErroApp catch (e) {
      setState(() => _erro = e.codigo == 'sem_conexao' ? 'Sem internet. Conecte-se para receber o código.' : e.mensagem);
    } finally {
      // token de uso único: com ou sem erro, pede outro
      _captcha.reiniciar();
      if (mounted) {
        setState(() {
          _token = null;
          _enviando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final whatsapp = ref.watch(recursosLoginProvider).value?.otpWhatsapp ?? false;
    final pode = _e164 != null && _token != null && !_enviando && _esperar <= 0;
    const muted = TextStyle(fontSize: 14, color: CoresCotaCerta.textoSecundario);

    return Scaffold(
      // PGX-441: na reautenticação dá para desistir e voltar à tela que pediu.
      appBar: widget.reautenticar
          ? AppBar(leading: VoltarOuIr(widget.redirectTo ?? '/perfil'))
          : null,
      body: CorpoLimitado(
        // PGX-440: o rodapé fica embaixo, mas rola junto em tela pequena com fonte grande.
        child: CustomScrollView(
          slivers: [
            SliverFillRemaining(
              hasScrollBody: false,
              child: Column(
          children: [
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        ExcludeSemantics(child: MarcaCotaCerta()),
                        SizedBox(width: 8),
                        Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: PalavraMarca())),
                      ],
                    ),
                    const SizedBox(height: 22),
                    TituloTela(widget.reautenticar ? 'Confirme seu celular' : 'Entrar com seu celular'),
                    const SizedBox(height: 10),
                    Text(
                      widget.reautenticar
                          ? 'Para pedir a exclusão, confirme que o celular é seu com um código novo.'
                          : whatsapp
                              ? 'Sem senha para lembrar. Vamos mandar um código pelo WhatsApp.'
                              : 'Sem senha para lembrar. Vamos mandar um código por SMS.',
                      style: muted.copyWith(fontSize: 16),
                    ),
                    const SizedBox(height: 18),
                    const Text('Número do celular', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                    const SizedBox(height: 8),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          label: 'Brasil, código +55',
                          excludeSemantics: true,
                          child: Container(
                            height: 56,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: CoresCotaCerta.papel,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: CoresCotaCerta.linha, width: 1.5),
                            ),
                            child: const Text('+55', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            key: const Key('campo-celular'),
                            controller: _celular,
                            readOnly: widget.reautenticar,
                            keyboardType: TextInputType.phone,
                            autofillHints: const [AutofillHints.telephoneNumberNational],
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[0-9()\s\-+]')),
                              LengthLimitingTextInputFormatter(20),
                            ],
                            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600, letterSpacing: .4),
                            decoration: InputDecoration(
                              hintText: '(69) 99999-0002',
                              filled: true,
                              fillColor: CoresCotaCerta.papel,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                              errorText: _mostrarErroNumero ? mensagemDoCodigo('telefone_invalido') : null,
                            ),
                            onChanged: (_) => setState(() {}),
                            onSubmitted: (_) => pode ? _enviar() : null,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Center(child: _widgetCaptcha),
                    if (_esperar > 0) ...[
                      const SizedBox(height: 12),
                      FaixaAviso('Tente de novo em ${minutosSegundos(_esperar)}', tipo: TipoFaixa.alerta),
                    ],
                    if (_erro != null) ...[
                      const SizedBox(height: 12),
                      FaixaAviso(_erro!, tipo: TipoFaixa.erro),
                    ],
                    const SizedBox(height: 20),
                    const _Confianca(
                      Icons.lock_outline,
                      'Seu número só serve para entrar e para o organizador saber que a cota é sua.',
                    ),
                    const SizedBox(height: 12),
                    const _Confianca(Icons.eighteen_up_rating_outlined, 'Só para maiores de 18 anos.'),
                  ],
                ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: pode ? _enviar : null,
                      child: _enviando
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(strokeWidth: 2.5, color: CoresCotaCerta.papel),
                            )
                          : const Text('Receber código'),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Leia os ', style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
                      _Link('Termos de uso', () => mostrarDocumento(context, 'termos_uso')),
                      const Text(' e a ', style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
                      _Link('Política de privacidade', () => mostrarDocumento(context, 'politica_privacidade')),
                      const Text('.', style: TextStyle(fontSize: 13, color: CoresCotaCerta.textoSecundario)),
                    ],
                  ),
                ],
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

class _Confianca extends StatelessWidget {
  const _Confianca(this.icone, this.texto);
  final IconData icone;
  final String texto;
  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, size: 20, color: CoresCotaCerta.esmeralda),
          const SizedBox(width: 12),
          Expanded(child: Text(texto, style: const TextStyle(fontSize: 14, color: CoresCotaCerta.textoSecundario))),
        ],
      );
}

class _Link extends StatelessWidget {
  const _Link(this.texto, this.aoTocar);
  final String texto;
  final VoidCallback aoTocar;
  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: aoTocar,
        style: TextButton.styleFrom(
          // PGX-433: sem respiro lateral; o espaço já está nos textos ao redor ("privacidade." sem espaço).
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 44),
          foregroundColor: CoresCotaCerta.esmeralda,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, decoration: TextDecoration.underline),
        ),
        child: Text(texto),
      );
}
