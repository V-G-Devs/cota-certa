import { assertEquals } from "jsr:@std/assert@1";
import { urlDoBanco } from "./banco.ts";

Deno.test("stack local: nome do contêiner com '_' vira o apelido db.supabase.internal", () => {
  assertEquals(
    urlDoBanco("postgresql://postgres:postgres@supabase_db_cota-certa:5432/postgres"),
    "postgresql://postgres:postgres@db.supabase.internal:5432/postgres",
  );
});

Deno.test("host de produção fica como está", () => {
  const url = "postgresql://postgres.abc:senha@aws-0-sa-east-1.pooler.supabase.com:6543/postgres";
  assertEquals(urlDoBanco(url), url);
});
