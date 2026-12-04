// Smoke de integração do X06 no stack local, incluindo o papel da conexão da Edge.
import { assertEquals } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3";

const api = Deno.env.get("SUPABASE_URL") ?? "http://127.0.0.1:54321";
const apikey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const segredoLocal = Deno.env.get("JWT_SECRET") ??
  "super-secret-jwt-token-with-at-least-32-characters-long";
const db = Deno.env.get("DB_URL_LOCAL") ??
  "postgresql://postgres:postgres@127.0.0.1:54322/postgres";

function encodeBase64Url(dados: Uint8Array | ArrayBuffer): string {
  return btoa(String.fromCharCode(...new Uint8Array(dados)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function jwtDe(authId: string, aal: "aal1" | "aal2"): Promise<string> {
  const agora = Math.floor(Date.now() / 1000);
  const encoder = new TextEncoder();
  const payload = {
    sub: authId,
    role: "authenticated",
    aud: "authenticated",
    aal,
    iat: agora,
    exp: agora + 300,
  };
  const corpo = encodeBase64Url(encoder.encode(JSON.stringify({ alg: "HS256", typ: "JWT" }))) +
    "." + encodeBase64Url(encoder.encode(JSON.stringify(payload)));
  const chave = await crypto.subtle.importKey(
    "raw",
    encoder.encode(segredoLocal),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const assinatura = await crypto.subtle.sign("HMAC", chave, encoder.encode(corpo));
  return corpo + "." + encodeBase64Url(assinatura);
}

async function painel(jwt: string, corpo: Record<string, unknown>) {
  const resposta = await fetch(`${api}/functions/v1/painel_ocorrencias`, {
    method: "POST",
    headers: { apikey, authorization: `Bearer ${jwt}`, "content-type": "application/json" },
    body: JSON.stringify(corpo),
  });
  return { status: resposta.status, dados: await resposta.json() };
}

Deno.test("X06 valida aal2, lista no formato do app e rejeita uma triagem concorrente", async () => {
  const sql = postgres(db, { max: 1, prepare: false });
  const usuarios = [crypto.randomUUID(), crypto.randomUUID()];
  const fone = `+55698${String(Date.now()).slice(-6)}`;
  const ocorrenciaId = crypto.randomUUID();
  try {
    await sql`
      insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at,
        confirmation_token, recovery_token, email_change_token_new, email_change, phone_change,
        phone_change_token, email_change_token_current, reauthentication_token)
      select u, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
        ${fone} || pos, now(), now(), now(), '', '', '', '', '', '', '', ''
      from unnest(${usuarios}::uuid[]) with ordinality a(u, pos)
    `;
    await sql`
      insert into public.equipe_papel (perfil_id, papel, motivo)
      select p.id, 'triagem', 'teste F15' from public.perfil p where p.auth_id = any(${usuarios}::uuid[])
    `;
    await sql`
      insert into public.ocorrencia (id, protocolo, origem, tipo, prioridade)
      values (${ocorrenciaId}, public.gerar_protocolo(), 'sistema', 'denuncia', 'critica')
    `;

    const semMfa = await painel(await jwtDe(usuarios[0], "aal1"), { acao: "listar" });
    assertEquals(semMfa, { status: 403, dados: { codigo: "mfa_exigido" } });
    const jwts = await Promise.all(usuarios.map((uid) => jwtDe(uid, "aal2")));
    const fila = await painel(jwts[0], { acao: "listar", estado: "recebida" });
    assertEquals(fila.status, 200, JSON.stringify(fila.dados));
    assertEquals(
      fila.dados.itens.find((item: { id: string }) => item.id === ocorrenciaId)?.versao,
      1,
    );

    const comando = {
      acao: "triar",
      ocorrencia_id: ocorrenciaId,
      estado: "em_triagem",
      prioridade: "alta",
      versao: 1,
      motivo: "Triagem concorrente",
    };
    const resultados = await Promise.all(jwts.map((jwt) => painel(jwt, comando)));
    assertEquals(resultados.map((r) => r.status).sort(), [200, 409]);
    assertEquals(resultados.find((r) => r.status === 409)?.dados, {
      codigo: "versao_desatualizada",
    });
  } finally {
    try {
      await sql.begin(async (tx) => {
        await tx`set local session_replication_role = replica`;
        await tx`delete from public.ocorrencia_decisao where ocorrencia_id = ${ocorrenciaId}`;
        await tx`delete from public.ocorrencia where id = ${ocorrenciaId}`;
        await tx`delete from public.equipe_papel where perfil_id in (
          select id from public.perfil where auth_id = any(${usuarios}::uuid[])
        )`;
        await tx`delete from public.perfil where auth_id = any(${usuarios}::uuid[])`;
        await tx`delete from auth.users where id = any(${usuarios}::uuid[])`;
      });
    } finally {
      await sql.end();
    }
  }
});
