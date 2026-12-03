// F03 (integração, stack local de verdade): login por código → perfil criado pelo trigger → termos
// aceitos → listar_meus_boloes → pedido de exclusão com o JWT real do GoTrue (claim amr) → consulta
// pública. Rodar logo após `supabase db reset` (usa o número de teste 3; o pedido de exclusão deixa a
// conta em exclusão até o próximo reset).
import { assert, assertEquals, assertMatch } from "jsr:@std/assert@1";
import { CAPTCHA, CODIGO, FONE_3, novo } from "./_cliente.ts";

Deno.test("login real → perfil → aceite → meus bolões → pedido de exclusão", async (t) => {
  const c = novo();
  const envio = await c.auth.signInWithOtp({ phone: FONE_3, options: { captchaToken: CAPTCHA } });
  assertEquals(envio.error, null);
  const { data, error } = await c.auth.verifyOtp({ phone: FONE_3, token: CODIGO, type: "sms" });
  assertEquals(error, null);
  assert(data.session);

  await t.step("perfil criado pelo trigger, verificado, com termos pendentes", async () => {
    const r = await c.rpc("ler_minha_conta");
    assertEquals(r.error, null);
    assertEquals(r.data.telefone, FONE_3);
    assert(r.data.verificado_em);
    assertEquals(r.data.status, "ativo");
    assertEquals(r.data.aceites_pendentes, true);
    assertEquals(r.data.ja_aceitou, false);
  });

  await t.step("lê os documentos e aceita as versões vigentes com 18+", async () => {
    const docs = await c.rpc("ler_documentos_vigentes");
    assertEquals(docs.error, null);
    assertEquals(docs.data.length, 2);
    const versoes = Object.fromEntries(
      docs.data.map((d: { tipo: string; versao: number }) => [d.tipo, d.versao]),
    );
    const aceite = await c.rpc("registrar_aceites_conta", {
      p_versoes: versoes,
      p_declarou_18: true,
    });
    assertEquals(aceite.error, null);
    assertEquals(aceite.data.aceites.length, 2);
    const conta = await c.rpc("ler_minha_conta");
    assertEquals(conta.data.aceites_pendentes, false);
  });

  await t.step("edita o nome com a revisão", async () => {
    const r = await c.rpc("atualizar_perfil", {
      p_nome: "Pessoa de Teste",
      p_nome_curto: null,
      p_revisao: 1,
    });
    assertEquals(r.error, null);
    assertEquals(r.data.nome_curto, "Pessoa T.");
    const conflito = await c.rpc("atualizar_perfil", {
      p_nome: "Outra",
      p_nome_curto: null,
      p_revisao: 1,
    });
    assertEquals(conflito.error?.code, "P0001");
    assertEquals(conflito.error?.message, "revisao_conflito");
  });

  await t.step("lista de bolões vazia", async () => {
    const r = await c.rpc("listar_meus_boloes");
    assertEquals(r.error, null);
    assertEquals(r.data, { itens: [], proximo_cursor: null });
  });

  await t.step(
    "pedido de exclusão aceita o JWT real (amr otp recente) e a consulta pública",
    async () => {
      const imp = await c.rpc("consultar_impedimentos_exclusao");
      assertEquals(imp.error, null);
      assertEquals(imp.data.impedimentos, []);
      const p = await c.rpc("solicitar_exclusao", {
        p_confirmacao: "EXCLUIR",
        p_chave: crypto.randomUUID(),
      });
      assertEquals(p.error, null);
      assertMatch(p.data.protocolo, /^PRV-[0-9A-HJKMNP-TV-Z]{4}-[0-9A-HJKMNP-TV-Z]{4}$/);
      assertEquals(p.data.recibo.length, 24);
      const consulta = await novo().rpc("consultar_pedido_privacidade", {
        p_protocolo: p.data.protocolo,
        p_recibo: p.data.recibo,
      });
      assertEquals(consulta.error, null);
      assertEquals(consulta.data.estado, "solicitado");
      const conta = await c.rpc("ler_minha_conta");
      assertEquals(conta.data.pedido_privacidade.protocolo, p.data.protocolo);
    },
  );

  await t.step("visitante não lê conta nem lista bolões", async () => {
    const r = await novo().rpc("ler_minha_conta");
    assert(r.error);
    const docs = await novo().rpc("ler_documentos_vigentes");
    assertEquals(docs.error, null);
    assertEquals(docs.data.every((d: { aceito: boolean }) => d.aceito === false), true);
  });

  await c.auth.signOut({ scope: "local" });
});
