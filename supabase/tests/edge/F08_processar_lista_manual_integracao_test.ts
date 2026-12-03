// F08 (integração, banco local de verdade): modo "Eu escolho os números" (D-13.1). Os jogos
// manuais gravados no banco chegam à Edge `processar_lista` (dependências reais), entram primeiro na
// lista com origem `manual` e a sobra é completada com surpresinha (item 19).
// Rodar com o banco local no ar: `deno test --allow-net --allow-env --allow-read supabase/tests/edge/`.
import { assertEquals } from "jsr:@std/assert@1";
import postgres from "npm:postgres@3";
import { depsBanco } from "../../functions/processar_lista/banco.ts";
import { processar } from "../../functions/processar_lista/processar.ts";

// Banco local do `supabase start` (credencial pública de desenvolvimento, não é segredo).
const DB_URL = Deno.env.get("DB_URL_LOCAL") ??
  "postgresql://postgres:postgres@127.0.0.1:54322/postgres";
const SEMENTE = "00".repeat(31) + "2a";

Deno.test("processar_lista com o banco: jogos manuais primeiro e sobra em surpresinha", async () => {
  const sql = postgres(DB_URL, { max: 1, prepare: false, onnotice: () => {} });
  const sufixo = String(Date.now()).slice(-6);
  const fones = [0, 1, 2, 3].map((i) => `+55698${sufixo}${i}`);
  try {
    // Organizador e três participantes; dois com 2 cotas pagas e um com 2 cotas a confirmar.
    await sql`
      insert into auth.users (id, instance_id, aud, role, phone, phone_confirmed_at, created_at, updated_at)
      select gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
             f, now(), now(), now()
        from unnest(${fones}::text[]) f`;
    const perfis = await sql<{ id: string }[]>`
      select p.id from public.perfil p join auth.users u on u.id = p.auth_id
       where u.phone = any(${fones}::text[]) order by u.phone`;
    const [org, p1, p2, p3] = perfis.map((p) => p.id);

    const [{ id: bolao }] = await sql<{ id: string }[]>`
      insert into public.bolao (
        organizador_id, concurso_id, nome, cor, estado, tipo, canal_registro, modo_pix, modo_numeros,
        formato, cota_ct, total_cotas, max_por_pessoa, fecha_em, config_versao_id, semente_cifrada
      )
      select ${org}::uuid, c.id, 'Bolao manual F08', 'floresta', 'aberto', 'amigos', 'loterica', 'simples',
             'manual', 'so6', 2500, 6, 2, now() - interval '3 hours', cfg.id, interno.cifrar(${SEMENTE})
        from (select id from public.concurso where modalidade = 'megasena' order by numero limit 1) c,
             (select id from public.config_loteria where modalidade = 'megasena' and versao = 1) cfg
      returning id`;
    await sql`
      update public.bolao set compromisso_semente = interno.compromisso_semente(id, decode(${SEMENTE}, 'hex'))
       where id = ${bolao}::uuid`;
    await sql`insert into public.bolao_papel (bolao_id, perfil_id, papel) values (${bolao}::uuid, ${org}::uuid, 'organizador')`;

    const parts: string[] = [];
    for (const [i, perfil] of [p1, p2, p3].entries()) {
      const [{ id }] = await sql<{ id: string }[]>`
        insert into public.participante (bolao_id, perfil_id, nome_curto, status, origem)
        values (${bolao}::uuid, ${perfil}::uuid, ${"Part " + i}, 'ativo', 'app') returning id`;
      parts.push(id);
      await sql`
        insert into public.cota (bolao_id, numero, titular_id, estado, valor_ct)
        values (${bolao}::uuid, ${2 * i + 1}, ${id}::uuid, ${i < 2 ? "paga" : "reservada"}, 2500),
               (${bolao}::uuid, ${2 * i + 2}, ${id}::uuid, ${i < 2 ? "paga" : "reservada"}, 2500)`;
    }
    await sql`
      insert into public.sugestao (bolao_id, participante_id, dezenas, surpresinha) values
        (${bolao}::uuid, ${parts[0]}::uuid, '{4,8,15,16,23,42}', false),
        (${bolao}::uuid, ${parts[1]}::uuid, '{4,8,15,33,44,55}', false),
        (${bolao}::uuid, ${parts[2]}::uuid, '{1,2,3,57,58,59}', false)`;

    await sql`
      insert into public.jogo_manual (bolao_id, ordem, dezenas, salvo_em) values
        (${bolao}::uuid, 1, '{1,2,3,4,5,6,7}', now()),
        (${bolao}::uuid, 2, '{10,20,30,40,50,60}', now())`;

    // 4 cotas pagas = 10.000: um jogo de 7 (4.200) + um de 6 (600) + 8 de 6 da surpresinha, sobra 400.
    await sql`select interno.fechar_bolao_servico(${bolao}::uuid)`;
    const prov = await processar({ bolao_id: bolao, base: "provisoria" }, depsBanco(sql));
    assertEquals(prov.jogos, 10);
    const jogos = await sql<{ ordem: number; dezenas: number[]; origem: string }[]>`
      select ordem, dezenas::int[] as dezenas, origem from public.jogo
       where lista_id = ${prov.lista_id}::uuid order by ordem`;
    assertEquals(jogos[0].dezenas, [1, 2, 3, 4, 5, 6, 7]);
    assertEquals(jogos[1].dezenas, [10, 20, 30, 40, 50, 60]);
    assertEquals(jogos.slice(0, 2).map((j) => j.origem), ["manual", "manual"]);
    assertEquals(new Set(jogos.slice(2).map((j) => j.origem)), new Set(["surpresinha"]));
    const [lista] = await sql<{ custo_ct: string; sobra_ct: string }[]>`
      select custo_ct, sobra_ct from public.lista_jogos where id = ${prov.lista_id}::uuid`;
    assertEquals([Number(lista.custo_ct), Number(lista.sobra_ct)], [9600, 400]);
  } finally {
    // Limpeza: lista selada e auditoria são imutáveis por trigger; desliga triggers só nesta sessão.
    await sql.begin(async (tx) => {
      await tx`set local session_replication_role = replica`;
      await tx`create temp table b_ on commit drop as
        select b.id from public.bolao b join public.perfil p on p.id = b.organizador_id
          join auth.users u on u.id = p.auth_id where u.phone = ${fones[0]}`;
      await tx`delete from public.ocorrencia_privado where ocorrencia_id in (select id from public.ocorrencia where bolao_id in (select id from b_))`;
      await tx`delete from public.ocorrencia where bolao_id in (select id from b_)`;
      await tx`delete from public.jogo where lista_id in (select id from public.lista_jogos where bolao_id in (select id from b_))`;
      await tx`delete from public.lista_jogos where bolao_id in (select id from b_)`;
      await tx`delete from public.cota_elegivel where fechamento_id in (select id from public.fechamento where bolao_id in (select id from b_))`;
      await tx`delete from public.fechamento where bolao_id in (select id from b_)`;
      await tx`delete from public.sugestao where bolao_id in (select id from b_)`;
      await tx`delete from public.jogo_manual where bolao_id in (select id from b_)`;
      await tx`delete from public.cota where bolao_id in (select id from b_)`;
      await tx`delete from public.notificacao where bolao_id in (select id from b_)`;
      await tx`delete from public.evento_auditoria where bolao_id in (select id from b_)`;
      await tx`delete from public.participante where bolao_id in (select id from b_)`;
      await tx`delete from public.bolao_papel where bolao_id in (select id from b_)`;
      await tx`delete from public.bolao where id in (select id from b_)`;
      await tx`delete from public.perfil where auth_id in (select id from auth.users where phone = any(${fones}::text[]))`;
      await tx`delete from auth.users where phone = any(${fones}::text[])`;
    });
    await sql.end({ timeout: 5 });
  }
});
