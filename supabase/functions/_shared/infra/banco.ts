// Conexão direta ao Postgres para funções de serviço que chamam o esquema `interno`
// (não exposto pelo PostgREST). Usa `SUPABASE_DB_URL` dos secrets da Edge.
import postgres from "npm:postgres@3";

export type Sql = ReturnType<typeof postgres>;

export async function comBanco<T>(fn: (sql: Sql) => Promise<T>): Promise<T> {
  const url = Deno.env.get("SUPABASE_DB_URL");
  if (!url) {
    throw new Error("SUPABASE_DB_URL ausente");
  }
  const sql = postgres(url, { max: 1, prepare: false });
  try {
    return await fn(sql);
  } finally {
    await sql.end({ timeout: 5 });
  }
}
