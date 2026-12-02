// Converte os artboards M0x-*.dc.html em HTML puro (estado inicial do renderVals: on=true).
const fs = require('fs');
const path = require('path');
const DESIGN = path.resolve(__dirname, '..', '..');
const PROJ = path.join(DESIGN, 'canvas', 'project');
const OUT = path.join(DESIGN, 'videos', 'src');

const fontMap = {
  dc81c9063a4e930d825c373f88c5585c: 'ClashDisplay-500',
  '2d5adcdfc76ba4230ab2d8f80ce72d88': 'ClashDisplay-600',
  b9b81f73b707a5cf3e07f026f59cb6fb: 'ClashDisplay-700',
  '2c9a463b1076f4881f73586fd3416008': 'Satoshi-400',
  '073beac629f84c294ba31c14a721a931': 'Satoshi-500',
  '200377c39490a57c166ae4bc2c31163d': 'Satoshi-700',
};
let kit = fs.readFileSync(path.join(DESIGN, 'canvas', 'kit', 'cc-kit.css'), 'utf8');
kit = kit.replace(/\/_blob\/([a-f0-9]+)/g, (m, h) => {
  if (!fontMap[h]) throw new Error('blob desconhecido no kit: ' + h);
  return `../../fonts/${fontMap[h]}.woff2`;
}).replace(/font-display:swap/g, 'font-display:block');
fs.writeFileSync(path.join(OUT, 'cc-kit.css'), kit);

const HIDE_CAP = process.env.HIDE_CAP === '1';
for (const f of fs.readdirSync(PROJ).filter(f => /^M0\d-Anim-.*\.dc\.html$/.test(f))) {
  const id = f.slice(0, 3);
  let h = fs.readFileSync(path.join(PROJ, f), 'utf8');
  h = h.replace(/<script src="\.\/support\.js"><\/script>\n?/, '');
  h = h.replace(/<link rel="stylesheet" href="\/_blob\/dc0888baf90dcb4bb18e3f21929d2e41">/, '<link rel="stylesheet" href="cc-kit.css">');
  h = h.replace(/<script type="text\/x-dc"[\s\S]*?<\/script>\n?/, '');
  h = h.replace(/<\/?x-dc>\n?/g, '').replace(/<\/?helmet>\n?/g, '');
  // on = true no estado inicial -> mantém o conteúdo do sc-if
  h = h.replace(/<sc-if value="\{\{ on \}\}"[^>]*>\n?/g, '').replace(/<\/sc-if>\n?/g, '');
  // botão Repetir: remove (onClick era hole de função)
  h = h.replace(/<button class="m\d-replay"[\s\S]*?<\/button>\n?/g, '');
  if (/\{\{|<sc-|_blob/.test(h)) throw new Error(`${f}: restou hole/sc-/blob`);
  const extra = `<style>html,body{margin:0;background:#0A1F1A;width:390px;height:844px;overflow:hidden}${HIDE_CAP ? `.${id.replace('M0', 'm')}-cap{display:none}` : ''}</style>\n</head>`;
  h = h.replace('</head>', extra);
  fs.writeFileSync(path.join(OUT, id + '.html'), h);
  console.log('ok', id);
}
