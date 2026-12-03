import { assertEquals } from "jsr:@std/assert@1";
import { decode, Image } from "https://deno.land/x/imagescript@1.3.0/mod.ts";
import { borrarArea, detectarMime } from "./imagem.ts";

const fixtureJpg = Deno.readFileSync(new URL("./fixtures/bilhete.jpg", import.meta.url));

Deno.test("detectarMime reconhece JPEG do fixture, PNG e WebP, e rejeita GIF89a", () => {
  assertEquals(detectarMime(fixtureJpg), "image/jpeg");
  assertEquals(
    detectarMime(new Uint8Array([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])),
    "image/png",
  );
  assertEquals(
    detectarMime(new TextEncoder().encode("RIFF\x00\x00\x00\x00WEBP")),
    "image/webp",
  );
  assertEquals(detectarMime(new TextEncoder().encode("GIF89a\x01\x00")), null);
});

Deno.test("borrarArea mantem dimensoes, muda pixels na area e preserva canto oposto", async () => {
  const original = (await decode(fixtureJpg)) as Image;
  const borradaBytes = await borrarArea(fixtureJpg, {
    x: 0.25,
    y: 0.375,
    largura: 0.5,
    altura: 0.375,
  });

  assertEquals(detectarMime(borradaBytes), "image/jpeg");
  const borrada = (await decode(borradaBytes)) as Image;
  assertEquals(borrada.width, original.width);
  assertEquals(borrada.height, original.height);

  // Canto oposto (10, 10) fora da área (+10% margem): cor azul sólida preservada.
  const cantoAntes = Image.colorToRGBA(original.getPixelAt(10, 10));
  const cantoDepois = Image.colorToRGBA(borrada.getPixelAt(10, 10));
  for (let i = 0; i < 3; i++) {
    assertEquals(Math.abs(cantoAntes[i] - cantoDepois[i]) <= 8, true);
  }

  // Dentro da área das listras branco/preto: a pixelização homogeneíza os blocos (contraste cai muito).
  let mudou = 0;
  for (let x = 70; x <= 170; x += 2) {
    const antes = Image.colorToRGBA(original.getPixelAt(x, 90));
    const depois = Image.colorToRGBA(borrada.getPixelAt(x, 90));
    const diff = Math.abs(antes[0] - depois[0]) + Math.abs(antes[1] - depois[1]) +
      Math.abs(antes[2] - depois[2]);
    if (diff > 60) mudou++;
  }
  assertEquals(mudou > 20, true);
});
