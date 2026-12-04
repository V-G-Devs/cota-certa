// F11 (integração, stack local de verdade com o edge-runtime): a Edge painel_resultado (porta do X09)
// com JWT de pessoas reais. O operador sai do JWT, nunca do corpo; pessoa sem papel `resultado` recebe
// 403; a segunda pessoa não vê as dezenas da proposta antes de digitar (L-70); quem propôs não confirma
// de novo; dezena diferente não confirma; a segunda pessoa diferente torna o resultado oficial e as duas
// confirmações ficam gravadas com o vínculo; o reenvio com a mesma chave devolve o oficial sem gravar de
// novo; dezena fora de 1..60 nunca é gravada.
// Rodar com o stack completo (`supabase start`): `deno test --allow-net --allow-env --allow-read supabase/tests/edge/`.
import { assert, assertEquals } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3";

// Valores públicos do stack local de desenvolvimento (não são segredos).
const DB_URL = Deno.env.get("DB_URL_LOCAL") ??
  "postgresql://postgres:postgres@127.0.0.1:54322/postgres";
const URL_API = Deno.env.get("SUPABASE_URL") ?? Deno.env.get("API_URL") ?? "http://127.0.0.1:54321";
const CHAVE = Deno.env.get("SUPABASE_ANON_KEY") ?? Deno.env.get("PUBLISHABLE_KEY") ?? "";
const JWT_SECRET = Deno.env.get("JWT_SECRET") ??
  "super-secret-jwt-token-with-at-least-32-characters-long";

function b64url(dados: Uint8Array | string): string {
  const bytes = typeof dados === "string" ? new TextEncoder().encode(dados) : dados;
  return btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(
    /=+$/,
    "",
  );
}

/** JWT HS256 do usuário local, como o Auth emitiria depois do SMS (aal1) e do TOTP (aal2). */
async function jwtDe(authId: string, aal: "aal1" | "aal2" = "aal2"): Promise<string> {
  const agora = Math.floor(Date.now() / 1000);
  const corpo = b64url(JSON.stringify({ alg: "HS256", typ: "JWT" })) + "." + b64url(JSON.stringify({
    sub: authId,
    role: "authenticated",
    aud: "authenticated",
    iat: agora,
    exp: agora + 600,
    aal,
    amr: aal === "aal2"
      ? [{ method: "totp", timestamp: agora }, { method: "otp", timestamp: agora }]
      : [{ method: "otp", timestamp: agora }],
  }));
  const chave = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(JWT_SECRET),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const assinatura = new Uint8Array(
    await crypto.subtle.sign("HMAC", chave, new TextEncoder().encode(corpo)),
  );
  return `${corpo}.${b64url(assinatura)}`;
}

async function painel(
  jwt: string,
  corpo: unknown,
): Promise<{ status: number; json: Record<string, unknown> }> {
  const r = await fetch(`${URL_API}/functions/v1/painel_resultado`, {
    method: "POST",
    headers: { apikey: CHAVE, authorization: `Bearer ${jwt}`, "content-type": "application/json" },
    body: JSON.stringify(corpo),
  });
  return { status: r.status, json: await r.json() };
}

Deno.test("painel_resultado com JWT real: duas pessoas diferentes sobre o mesmo hash (F11)", async (t) => {
  const sql = postgres(DB_URL, { max: 1, prepare: false, onnotice: () => {} });
  const sufixo = String(Date.now()).slice(-6);
  const fones = ["1", "2", "3"].map((i) => `+55698${sufixo}${i}`);
  const numero = 9_000_000 + Number(sufixo);
  const limpar = async () => {
    await sql.begin(async (tx) => {
      await tx`set local session_replication_role = replica`;
      const resultados = tx`select r.id from public.resultado r
                              join public.concurso c on c.id = r.concurso_id where c.numero = ${numero}`;
      await tx`delete from public.resultado_confirmacao where resultado_id in (${resultados})`;
      await tx`delete from public.resultado where id in (${resultados})`;
      await tx`delete from public.concurso where numero = ${numero}`;
      await tx`delete from public.comando_idempotente where escopo in (select 'confirmar_resultado:' || p.id
                 from public.perfil p join auth.users u on u.id = p.auth_id where u.phone = any(${fones}::text[]))`;
      await tx`delete from public.equipe_papel where perfil_id in (select p.id from public.perfil p
                 join auth.users u on u.id = p.auth_id where u.phone = any(${fones}::text[]))`;
      await tx`delete from public.perfil where auth_id in (select id from auth.users where phone = any(${fones}::text[]))`;
      await tx`delete from auth.users where phone = any(${fones}::text[])`;
    });
  };
  try {
    await limpar();
    await sql`
      insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at,
        confirmation_token, recovery_token, email_change_token_new, email_change, phone_change,
        phone_change_token, email_change_token_current, reauthentication_token)
      select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
             f, now(), now(), now(), '', '', '', '', '', '', '', ''
        from unnest(${fones}::text[]) f`;
    // A Edge resolve o operador por auth.getUser(jwt): o GoTrue não lê tokens nulos em auth.users.
    const pessoas = await sql<{ id: string; auth_id: string }[]>`
      select p.id, p.auth_id from public.perfil p join auth.users u on u.id = p.auth_id
       where u.phone = any(${fones}::text[]) order by u.phone`;
    const [ana, bia, carlos] = pessoas;
    await sql`insert into public.equipe_papel (perfil_id, papel, ativo, motivo)
              values (${ana.id}, 'resultado', true, 'teste F11'), (${bia.id}, 'resultado', true, 'teste F11')`;
    const [{ id: concurso }] = await sql<{ id: string }[]>`
      insert into public.concurso (config_id, modalidade, numero, nome, fuso, encerra_apostas_em,
                                   sorteio_previsto_em, origem_calendario)
      select cfg.id, 'megasena', ${numero}, 'Concurso F11 painel', 'America/Sao_Paulo',
             '2026-12-31 17:00:00-03', '2026-12-31 20:00:00-03', 'teste F11'
        from public.config_loteria cfg where cfg.modalidade = 'megasena' and cfg.versao = 1
      returning id`;
    const jwtAna = await jwtDe(ana.auth_id);
    const jwtBia = await jwtDe(bia.auth_id);
    const jwtCarlos = await jwtDe(carlos.auth_id);
    const dezenas = [4, 10, 17, 29, 44, 55];

    await t.step("operador sem MFA (aal1) recebe 403 mfa_exigido", async () => {
      const r = await painel(await jwtDe(ana.auth_id, "aal1"), { acao: "listar", concurso_id: concurso });
      assertEquals(r.status, 403);
      assertEquals(r.json.codigo, "mfa_exigido");
    });

    await t.step("pessoa sem papel resultado recebe 403", async () => {
      const r = await painel(jwtCarlos, { acao: "listar", concurso_id: concurso });
      assertEquals(r.status, 403);
      assertEquals(r.json.codigo, "sem_permissao");
    });

    await t.step("dezena fora de 1..60 não é gravada", async () => {
      const r = await painel(jwtAna, {
        acao: "propor",
        concurso_id: concurso,
        dezenas: [4, 10, 17, 29, 44, 61],
        faixas: {},
      });
      assertEquals(r.status, 409);
      assertEquals(r.json.codigo, "resultado_invalido");
      const [{ n }] = await sql<{ n: number }[]>`
        select count(*)::int as n from public.resultado where concurso_id = ${concurso}`;
      assertEquals(n, 0);
    });

    let resultadoId = "";
    const chaveBia = crypto.randomUUID();
    await t.step("ana propõe; o operador vem do JWT mesmo com outro no corpo", async () => {
      const r = await painel(jwtAna, {
        acao: "propor",
        concurso_id: concurso,
        dezenas: [55, 4, 10, 17, 29, 44],
        faixas: {},
        operador_id: bia.id,
      });
      assertEquals(r.status, 200);
      const res = r.json.resultado as Record<string, unknown>;
      assertEquals(res.estado, "provisorio");
      assertEquals(res.dezenas, dezenas);
      resultadoId = String(res.id);
      const [{ proposto_por }] = await sql<{ proposto_por: string }[]>`
        select proposto_por from public.resultado where id = ${resultadoId}`;
      assertEquals(proposto_por, ana.id);
    });

    await t.step("bia lista sem ver as dezenas; ana vê as que propôs", async () => {
      const rb = await painel(jwtBia, { acao: "listar", concurso_id: concurso });
      assertEquals(rb.status, 200);
      const vb = (rb.json.versoes as Record<string, unknown>[])[0];
      assertEquals(vb.id, resultadoId);
      assert(!("dezenas" in vb), "a segunda pessoa digita antes de ver");
      const ra = await painel(jwtAna, { acao: "listar", concurso_id: concurso });
      assertEquals((ra.json.versoes as Record<string, unknown>[])[0].dezenas, dezenas);
    });

    await t.step("quem propôs não confirma de novo", async () => {
      const r = await painel(jwtAna, {
        acao: "confirmar",
        resultado_id: resultadoId,
        dezenas,
        faixas: {},
      });
      assertEquals(r.status, 409);
      assertEquals(r.json.codigo, "operador_repetido");
    });

    await t.step("bia com uma dezena diferente não confirma", async () => {
      const r = await painel(jwtBia, {
        acao: "confirmar",
        resultado_id: resultadoId,
        dezenas: [4, 10, 17, 29, 44, 56],
        faixas: {},
      });
      assertEquals(r.status, 409);
      assertEquals(r.json.codigo, "conteudo_diferente");
    });

    await t.step(
      "bia confirma o mesmo hash e torna oficial, com operador forjado ignorado",
      async () => {
        const r = await painel(jwtBia, {
          acao: "confirmar",
          resultado_id: resultadoId,
          dezenas,
          faixas: {},
          operador_id: ana.id,
          chave: chaveBia,
        });
        assertEquals(r.status, 200);
        assertEquals((r.json.resultado as Record<string, unknown>).estado, "oficial");
        const conf = await sql<{ operador_id: string; tem_vinculo: boolean }[]>`
        select operador_id, (vinculo ->> 'tem_vinculo')::boolean as tem_vinculo
          from public.resultado_confirmacao where resultado_id = ${resultadoId} order by confirmado_em`;
        assertEquals(conf.map((c) => c.operador_id), [ana.id, bia.id]);
        assertEquals(conf.map((c) => c.tem_vinculo), [false, false]);
      },
    );

    await t.step(
      "bia repete Confirmar com a mesma chave (resposta perdida): recebe o oficial, sem gravar de novo",
      async () => {
        const r = await painel(jwtBia, {
          acao: "confirmar",
          resultado_id: resultadoId,
          dezenas,
          faixas: {},
          chave: chaveBia,
        });
        assertEquals(r.status, 200);
        const res = r.json.resultado as Record<string, unknown>;
        assertEquals([res.id, res.estado], [resultadoId, "oficial"]);
        const outra = await painel(jwtBia, {
          acao: "confirmar",
          resultado_id: resultadoId,
          dezenas,
          faixas: {},
          chave: crypto.randomUUID(),
        });
        assertEquals(outra.status, 409, "outra ação da bia continua recusada");
        const [{ n }] = await sql<{ n: number }[]>`
          select count(*)::int as n from public.resultado_confirmacao where resultado_id = ${resultadoId}`;
        assertEquals(n, 2);
      },
    );
  } finally {
    await limpar();
    await sql.end();
  }
});
