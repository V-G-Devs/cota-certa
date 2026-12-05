import { ok as assert, strictEqual as assertEquals } from "node:assert";
import { injetarMetatags } from "./_metatags.ts";

Deno.test("injeta og:title escapado antes de </head> e todos os valores sem HTML executavel", () => {
  const valor = `Bolão "da Firma" <2026> & 'amigos' $&`;
  const out = injetarMetatags("<html><head><title>Antigo</title></head><body>app</body></html>", {
    titulo: valor,
    descricao: valor,
    imagemUrl: valor,
    url: valor,
  });
  const escapado = "Bolão &quot;da Firma&quot; &lt;2026&gt; &amp; &#39;amigos&#39; $&amp;";
  assert(out.includes(`<meta property="og:title" content="${escapado}">`));
  for (
    const campo of [
      "og:title",
      "og:description",
      "og:image",
      "og:url",
      "twitter:title",
      "twitter:description",
      "twitter:image",
    ]
  ) {
    assert(out.includes(`="${campo}" content="${escapado}"`));
    assert(out.indexOf(campo) < out.indexOf("</head>"));
  }
  assertEquals(out.match(/<title>/g)?.length, 1);
  assert(out.includes(`<title>${escapado}</title>`));
  assert(out.includes("<body>app</body>"));
});

Deno.test("substitui bloco padrao sem duplicar tags e aceita HEAD maiusculo", () => {
  const html =
    '<HEAD><meta name="description" content="antiga"><!-- og:inicio --><meta property="og:title" content="antigo"><!-- og:fim --></HEAD>';
  const m = {
    titulo: "Novo",
    descricao: "Resumo",
    imagemUrl: "https://x/imagem.png",
    url: "https://x/b/CODIGO",
  };
  const out = injetarMetatags(injetarMetatags(html, m), m);
  assertEquals(out.match(/property="og:title"/g)?.length, 1);
  assertEquals(out.match(/name="description"/g)?.length, 1);
  assertEquals(out.match(/<title>/g)?.length, 1);
  assert(out.indexOf('content="Novo"') < out.indexOf("</HEAD>"));
});
