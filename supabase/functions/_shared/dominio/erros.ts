/** Erro do domínio: `codigo` em snake_case, no mesmo estilo dos erros de RPC. */
export class ErroDominio extends Error {
  constructor(readonly codigo: string, detalhe?: string) {
    super(detalhe ? `${codigo}: ${detalhe}` : codigo);
    this.name = "ErroDominio";
  }
}
