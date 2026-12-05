// Alternativa local quando Deno nao pode executar. CI continua usando Deno.
// Node >= 24 executa os mesmos testes TS; isto nao substitui deno check/fmt/lint.
import { test } from 'node:test';
globalThis.Deno = { test };
await import('../../hospedagem/functions/_metatags_test.ts');
await import('../../hospedagem/functions/_pagina_test.ts');
await import('../../hospedagem/functions/_contratos_integracao_test.ts');
