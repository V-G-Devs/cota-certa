// Conexão direta ao Postgres para funções de serviço que chamam o esquema `interno`
// (não exposto pelo PostgREST). Usa `SUPABASE_DB_URL` dos secrets da Edge.
import postgres from "npm:postgres@3";

export type Sql = ReturnType<typeof postgres>;

/**
 * No stack local da Supabase CLI o `SUPABASE_DB_URL` aponta para o nome do contêiner
 * (`supabase_db_<projeto>`), que o resolvedor do edge-runtime recusa por causa do `_`
 * (getaddrinfo ENOTFOUND). O mesmo contêiner responde pelo apelido `db.supabase.internal`.
 * Hosts de produção não têm `_` e passam sem mudança.
 */
export function urlDoBanco(url: string): string {
  const u = new URL(url);
  if (!u.hostname.includes("_")) return url;
  u.hostname = "db.supabase.internal";
  return u.toString();
}

export async function comBanco<T>(fn: (sql: Sql) => Promise<T>): Promise<T> {
  const url = Deno.env.get("SUPABASE_DB_URL");
  if (!url) {
    throw new Error("SUPABASE_DB_URL ausente");
  }
  const sql = postgres(urlDoBanco(url), { max: 1, prepare: false });
  try {
    return await fn(sql);
  } finally {
    await sql.end({ timeout: 5 });
  }
}
