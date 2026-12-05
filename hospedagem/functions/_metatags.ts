export type Metatags = {
  titulo: string;
  descricao: string;
  imagemUrl: string;
  url: string;
};

function escapar(valor: string): string {
  return valor.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;").replace(/'/g, "&#39;");
}

/** Substitui as tags da marca, mantendo o bootstrap e o restante do documento. */
export function injetarMetatags(html: string, m: Metatags): string {
  const meta = (atributo: string, nome: string, valor: string) =>
    `<meta ${atributo}="${nome}" content="${escapar(valor)}">`;
  const bloco = [
    `<title>${escapar(m.titulo)}</title>`,
    meta("property", "og:type", "website"),
    meta("property", "og:site_name", "Cota Certa"),
    meta("property", "og:title", m.titulo),
    meta("property", "og:description", m.descricao),
    meta("property", "og:image", m.imagemUrl),
    meta("property", "og:url", m.url),
    meta("name", "description", m.descricao),
    meta("name", "twitter:card", "summary_large_image"),
    meta("name", "twitter:title", m.titulo),
    meta("name", "twitter:description", m.descricao),
    meta("name", "twitter:image", m.imagemUrl),
  ].join("\n  ");
  return html.replace(
    /<head\b[^>]*>[\s\S]*?<\/head\s*>/i,
    (head) =>
      head.replace(/<!-- og:inicio -->[\s\S]*?<!-- og:fim -->/gi, "")
        .replace(/<title\b[^>]*>[\s\S]*?<\/title\s*>/gi, "")
        .replace(
          /<meta\b[^>]*(?:name|property)\s*=\s*["'](?:og:[^"']*|twitter:[^"']*|description)["'][^>]*>/gi,
          "",
        )
        .replace(/<\/head\s*>/i, (fim) => `  ${bloco}\n${fim}`),
  );
}
