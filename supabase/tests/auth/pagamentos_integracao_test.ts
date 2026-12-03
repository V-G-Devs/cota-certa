// F06 (integração, stack local de verdade com Edge Functions): o organizador publica; a participante
// reserva e pede o Pix pela Edge gerar_pix_cota com o JWT dela. Confere o BR Code (CRC, valor, txid e
// chave), que a chave em claro só sai dentro do br_code, que repetir reaproveita a tentativa e que
// ninguém além da titular gera o Pix da reserva; depois "Já paguei", confirmação do organizador e a
// leitura direta da tabela só com o próprio pagamento (RLS).
// Rodar com o stack completo (`supabase start`, com edge-runtime).
import { assert, assertEquals, assertMatch } from "jsr:@std/assert@1";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { crc16Ccitt } from "../../functions/_shared/dominio/pix_brcode.ts";
import { CAPTCHA, CODIGO, FONE_8, FONE_9, novo, URL } from "./_cliente.ts";

const CHAVE = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("PUBLISHABLE_KEY") ?? "";

async function entrar(fone: string): Promise<SupabaseClient> {
  const c = novo();
  const envio = await c.auth.signInWithOtp({ phone: fone, options: { captchaToken: CAPTCHA } });
  assertEquals(envio.error, null);
  const { error } = await c.auth.verifyOtp({ phone: fone, token: CODIGO, type: "sms" });
  assertEquals(error, null);
  const docs = await c.rpc("ler_documentos_vigentes");
  assertEquals(docs.error, null);
  const versoes = Object.fromEntries(
    docs.data.map((d: { tipo: string; versao: number }) => [d.tipo, d.versao]),
  );
  const aceite = await c.rpc("registrar_aceites_conta", {
    p_versoes: versoes,
    p_declarou_18: true,
  });
  assertEquals(aceite.error, null);
  return c;
}

async function jwtDe(c: SupabaseClient): Promise<string> {
  const { data } = await c.auth.getSession();
  return data.session!.access_token;
}

/** POST direto na Edge, como o app faz com functions.invoke. */
async function pedirPix(
  jwt: string | null,
  corpo: Record<string, unknown>,
): Promise<{ status: number; corpo: Record<string, unknown> }> {
  const r = await fetch(`${URL}/functions/v1/gerar_pix_cota`, {
    method: "POST",
    headers: {
      apikey: CHAVE,
      "content-type": "application/json",
      ...(jwt ? { authorization: `Bearer ${jwt}` } : {}),
    },
    body: JSON.stringify(corpo),
  });
  const texto = await r.text();
  let json: Record<string, unknown> = {};
  try {
    json = JSON.parse(texto);
  } catch {
    json = { bruto: texto };
  }
  return { status: r.status, corpo: json };
}

Deno.test("reserva → Pix pela Edge → Já paguei → confirmação (F06)", async (t) => {
  const org = await entrar(FONE_8);
  const ana = await entrar(FONE_9);
  const sufixo = crypto.randomUUID();

  const concursos = await org.rpc("listar_concursos_disponiveis");
  assertEquals(concursos.error, null);
  const criado = await org.rpc("criar_bolao", {
    p_nome: "Bolão do Pix 2026",
    p_concurso_id: concursos.data[0].id,
    p_cor: "floresta",
    p_chave_idempotencia: `pix-${sufixo}`,
  });
  assertEquals(criado.error, null);
  const bolaoId: string = criado.data.bolao_id;
  const codigo: string = criado.data.codigo;
  const edicao = await org.rpc("editar_rascunho", {
    p_bolao_id: bolaoId,
    p_campos: {
      chave_pix_tipo: "cpf",
      chave_pix: "529.982.247-25",
      nome_recebedor: "Carlos A. Silva",
      cota_ct: 2500,
      total_cotas: 20,
      max_por_pessoa: 4,
    },
  });
  assertEquals(edicao.error, null);
  const pub = await org.rpc("publicar_bolao", {
    p_bolao_id: bolaoId,
    p_chave_idempotencia: `pix-pub-${sufixo}`,
  });
  assertEquals(pub.error, null);

  const reserva = await ana.rpc("reservar_cotas", {
    p_codigo: codigo,
    p_quantidade: 2,
    p_nome: "Ana Pix Souza",
    p_dividida_com: null,
    p_declarou_18: true,
    p_versao_combinados: 1,
    p_chave_idempotencia: `pix-res-${sufixo}`,
  });
  assertEquals(reserva.error, null);
  const reservaId: string = reserva.data.reserva_id;
  let pagamentoId = "";

  await t.step("sem sessão: 401", async () => {
    const r = await pedirPix(null, { reserva_id: reservaId, chave_repeticao: `k-${sufixo}` });
    assertEquals(r.status, 401);
  });

  await t.step("titular recebe o BR Code certo, sem a chave fora do br_code", async () => {
    const r = await pedirPix(await jwtDe(ana), {
      reserva_id: reservaId,
      chave_repeticao: `k-${sufixo}`,
    });
    assertEquals(r.status, 200, JSON.stringify(r.corpo));
    const br = String(r.corpo.br_code);
    const txid = String(r.corpo.txid);
    assertEquals(txid, `${codigo}C01`, "txid = convite + menor cota");
    assertEquals(r.corpo.valor_ct, 5000);
    assertEquals(r.corpo.nome_recebedor, "Carlos A. Silva");
    assertMatch(br, /^000201/);
    assert(br.includes("0014br.gov.bcb.pix011152998224725"), "chave CPF normalizada no campo 26");
    assert(br.includes("540550.00"), "valor 50.00 no campo 54");
    assert(br.includes(`05${String(txid.length).padStart(2, "0")}${txid}`), "txid no campo 62");
    assertEquals(br.slice(-4), crc16Ccitt(br.slice(0, -4)), "CRC-16 confere");
    assert(!("chave" in r.corpo), "a chave em claro não sai solta");
    assert(!JSON.stringify({ ...r.corpo, br_code: "" }).includes("52998224725"));
    assertMatch(String(r.corpo.mascara_chave), /\*/);
    pagamentoId = String(r.corpo.pagamento_id);
  });

  await t.step("repetir reaproveita a tentativa", async () => {
    const r = await pedirPix(await jwtDe(ana), {
      reserva_id: reservaId,
      chave_repeticao: `k-${sufixo}`,
    });
    assertEquals(r.status, 200);
    assertEquals(r.corpo.pagamento_id, pagamentoId);
  });

  await t.step("organizador não gera o Pix da reserva de outra pessoa: 403", async () => {
    const r = await pedirPix(await jwtDe(org), {
      reserva_id: reservaId,
      chave_repeticao: `k-org-${sufixo}`,
    });
    assertEquals([r.status, r.corpo.codigo], [403, "sem_permissao"]);
  });

  await t.step("reserva inexistente: 404", async () => {
    const r = await pedirPix(await jwtDe(ana), {
      reserva_id: crypto.randomUUID(),
      chave_repeticao: `k-x-${sufixo}`,
    });
    assertEquals([r.status, r.corpo.codigo], [404, "reserva_inexistente"]);
  });

  await t.step(
    "Já paguei, confirmação do organizador e leitura só do próprio pagamento",
    async () => {
      const inf = await ana.rpc("informar_pagamento", { p_reserva_id: reservaId });
      assertEquals(inf.error, null);
      assertEquals(inf.data.pagamento_id, pagamentoId);

      const pessoas = await org.rpc("listar_pessoas", {
        p_bolao_id: bolaoId,
        p_filtro: "informados",
      });
      assertEquals(pessoas.error, null);
      assertEquals(pessoas.data.pessoas.length, 1);
      assertEquals(pessoas.data.pessoas[0].telefone, FONE_9.slice(1), "organizador vê o telefone");

      const lote = await org.rpc("conciliar_pagamentos_manuais", {
        p_bolao_id: bolaoId,
        p_itens: [{ reserva_id: reservaId, decisao: "confirmar" }],
        p_chave: `pix-conc-${sufixo}`,
      });
      assertEquals(lote.error, null);
      assertEquals(lote.data.itens[0].estado, "confirmado");

      const meus = await ana.from("pagamento").select("id, estado");
      assertEquals(meus.error, null);
      assertEquals(meus.data, [{ id: pagamentoId, estado: "confirmado" }]);
      const doOrg = await org.from("pagamento").select("id");
      assertEquals(doOrg.data, [], "organizador não lê a tabela direto; usa listar_pessoas");
      const tentativa = await ana.from("pagamento").update({ estado: "cancelado" }).eq(
        "id",
        pagamentoId,
      );
      assert(tentativa.error, "cliente não altera pagamento");
    },
  );

  await org.auth.signOut();
  await ana.auth.signOut();
});
