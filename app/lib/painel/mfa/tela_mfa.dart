import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../funcionalidades/auth/estado/sessao.dart';
import '../../nucleo/componentes.dart';

typedef FatorTotpPainel = ({String id, String? uri});

bool codigoTotpValido(String codigo) => RegExp(r'^[0-9]{6}$').hasMatch(codigo);

class MfaPainelRepositorio {
  const MfaPainelRepositorio(this._auth);
  final GoTrueClient _auth;

  Future<FatorTotpPainel> preparar() async {
    final mfa = _auth.mfa;
    final fatores = await mfa.listFactors();
    if (fatores.totp.isNotEmpty) {
      return (id: fatores.totp.first.id, uri: null);
    }
    final novo = await mfa.enroll(issuer: 'Cota Certa');
    return (id: novo.id, uri: novo.totp!.uri);
  }

  Future<Session?> verificar(String id, String codigo) async {
    final mfa = _auth.mfa;
    final desafio = await mfa.challenge(factorId: id);
    await mfa.verify(factorId: id, challengeId: desafio.id, code: codigo);
    return _auth.currentSession;
  }
}

final mfaPainelRepositorioProvider = Provider<MfaPainelRepositorio>(
  (ref) => MfaPainelRepositorio(ref.watch(authProvider)),
);

class TelaMfa extends ConsumerStatefulWidget {
  const TelaMfa({super.key});

  @override
  ConsumerState<TelaMfa> createState() => _TelaMfaState();
}

class _TelaMfaState extends ConsumerState<TelaMfa> {
  late Future<FatorTotpPainel> _fator;
  final _codigo = TextEditingController();
  bool _verificando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _fator = ref.read(mfaPainelRepositorioProvider).preparar();
  }

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _verificar(String id) async {
    setState(() {
      _verificando = true;
      _erro = null;
    });
    try {
      final sessao = await ref
          .read(mfaPainelRepositorioProvider)
          .verificar(id, _codigo.text);
      if (mounted) ref.read(sessaoProvider.notifier).definir(sessao);
    } catch (_) {
      if (mounted) {
        setState(
          () => _erro = 'Não foi possível verificar o código. Tente um novo.',
        );
      }
    } finally {
      if (mounted) setState(() => _verificando = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Verificação em duas etapas')),
    body: FutureBuilder<FatorTotpPainel>(
      future: _fator,
      builder: (context, estado) {
        if (estado.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final fator = estado.data;
        if (fator == null) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Não foi possível preparar a verificação.'),
                TextButton(
                  onPressed: () => setState(() {
                    _fator = ref.read(mfaPainelRepositorioProvider).preparar();
                  }),
                  child: const Text('Tentar de novo'),
                ),
              ],
            ),
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              padding: const EdgeInsets.all(24),
              shrinkWrap: true,
              children: [
                if (fator.uri case final uri?) ...[
                  const Text(
                    'Escaneie o código QR com seu aplicativo autenticador.',
                  ),
                  Center(
                    child: QrImageView(
                      data: uri,
                      size: 200,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _codigo,
                  enabled: !_verificando,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Código do autenticador',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                // PGX-428: erro em faixa colorida e afastado do botão.
                if (_erro case final erro?) ...[
                  FaixaAviso(erro, tipo: TipoFaixa.erro),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  onPressed: !_verificando && codigoTotpValido(_codigo.text)
                      ? () => _verificar(fator.id)
                      : null,
                  child: Text(
                    _verificando ? 'Verificando...' : 'Verificar código',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}
